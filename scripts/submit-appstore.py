#!/usr/bin/env python3
"""Submit an uploaded build for App Store review through the App Store Connect API.

Usage:
  python3 -I scripts/submit-appstore.py <macos|ios> <bundle-id> <version> <build> <notes-file>
  python3 -I scripts/submit-appstore.py <macos|ios> <bundle-id> <version> --check

The first form waits until App Store Connect has processed the build, finds the editable App Store version or creates
it with the manual release type, attaches the build, sets What's New to the notes file and submits the version for
review. The first version on a platform gets no What's New, because Apple refuses it there. The owner releases the
approved version by hand. --check prints the app, its versions on the platform and the
newest build, and changes nothing.

Config/appstore-api.local in the main checkout holds the lines ASC_KEY_ID=..., ASC_ISSUER_ID=... and an optional
ASC_KEY_PATH=.... The default key path is $HOME/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8. Environment
variables of the same names override the file. The script signs the token with /usr/bin/openssl, and never prints the
key or the token.
"""

import base64
import functools
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
API = "https://api.appstoreconnect.apple.com"
OPENSSL = "/usr/bin/openssl"
PLATFORMS = {"macos": "MAC_OS", "ios": "IOS"}
SETTINGS = ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH")
# Xcode's tools look for App Store Connect API keys in this folder too.
KEY_FOLDER = Path.home() / ".appstoreconnect" / "private_keys"
TOKEN_LIFETIME = 20 * 60
# States in which Apple lets a version be edited and submitted.
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}
# States that mean a version reached the App Store at some point.
# appVersionState says READY_FOR_DISTRIBUTION where the older appStoreState said READY_FOR_SALE.
RELEASED = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_VERSION", "DEVELOPER_REMOVED_FROM_SALE",
            "REMOVED_FROM_SALE"}
PROCESSING_LIMIT = 60 * 60
WHATS_NEW_LIMIT = 4000
VERSION = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+")
BUILD = re.compile(r"[0-9]+(\.[0-9]+){0,2}")
BUNDLE_ID = re.compile(r"[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+")


def fail(message):
    sys.exit(f"submit-appstore.py: {message}")


# ── Settings and token ──────────────────────────────────────────────────────


def main_checkout():
    """Ignored files exist only in the main checkout, which git worktree list names first."""
    result = subprocess.run(["git", "-C", str(REPO), "worktree", "list", "--porcelain"], capture_output=True,
                            text=True)
    if result.returncode != 0 or not result.stdout:
        return REPO
    return Path(result.stdout.splitlines()[0].removeprefix("worktree "))


def read_settings(path, env):
    """The key id, the issuer id and the key path from the settings file. The environment overrides the file."""
    values = {}
    if path.is_file():
        for line in path.read_text(encoding="utf-8").splitlines():
            key, sep, value = line.partition("=")
            if sep and key.strip() in SETTINGS:
                values[key.strip()] = value.strip()
    values.update({key: env[key] for key in SETTINGS if env.get(key)})
    for key in ("ASC_KEY_ID", "ASC_ISSUER_ID"):
        if not values.get(key):
            missing = "" if path.is_file() else ", which does not exist"
            fail(f"no {key}. Write the line {key}=<value> in {path}{missing}.")
    key_path = values.get("ASC_KEY_PATH") or str(KEY_FOLDER / f"AuthKey_{values['ASC_KEY_ID']}.p8")
    values["ASC_KEY_PATH"] = os.path.expanduser(key_path)
    return values


@functools.cache
def settings():
    return read_settings(main_checkout() / "Config" / "appstore-api.local", os.environ)


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der, size=32):
    """The r||s form that JWS needs, from the DER ECDSA signature that openssl writes. Raises ValueError."""
    if len(der) < 8 or der[0] != 0x30 or der[1] != len(der) - 2:
        raise ValueError("not a DER sequence of the stated length")
    rest, parts = der[2:], []
    for name in ("r", "s"):
        if len(rest) < 2 or rest[0] != 0x02:
            raise ValueError(f"no DER integer for {name}")
        length = rest[1]
        value, rest = rest[2:2 + length], rest[2 + length:]
        if length == 0 or len(value) != length:
            raise ValueError(f"{name} is cut short")
        if value[0] & 0x80:
            raise ValueError(f"{name} is negative")
        value = value.lstrip(b"\0")
        if not value or len(value) > size:
            raise ValueError(f"{name} is zero or longer than {size} bytes")
        parts.append(value.rjust(size, b"\0"))
    if rest:
        raise ValueError("bytes follow the two integers")
    return b"".join(parts)


def sign(data, key_path):
    """The raw ES256 signature of data, made by openssl with the key file."""
    if not os.path.isfile(key_path):
        fail(f"no key file at {key_path}. Save the .p8 key from App Store Connect there, or set ASC_KEY_PATH.")
    result = subprocess.run([OPENSSL, "dgst", "-sha256", "-sign", key_path], input=data, capture_output=True)
    if result.returncode != 0:
        fail(f"openssl could not sign with the key at {key_path}: {result.stderr.decode(errors='replace').strip()}")
    try:
        return der_to_raw(result.stdout)
    except ValueError as error:
        fail(f"openssl wrote no ECDSA P-256 signature ({error}). Check that {key_path} is the .p8 key from App Store "
             "Connect.")


def token(values, now=None):
    now = int(time.time()) if now is None else now
    header = {"alg": "ES256", "kid": values["ASC_KEY_ID"], "typ": "JWT"}
    claims = {"iss": values["ASC_ISSUER_ID"], "iat": now, "exp": now + TOKEN_LIFETIME, "aud": "appstoreconnect-v1"}
    signing_input = ".".join(b64url(json.dumps(part, separators=(",", ":")).encode()) for part in (header, claims))
    return f"{signing_input}.{b64url(sign(signing_input.encode(), values['ASC_KEY_PATH']))}"


def call(method, path, body=None):
    """The one place that talks to App Store Connect. Tests replace it."""
    request = urllib.request.Request(
        API + path,
        method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Authorization": f"Bearer {token(settings())}", "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            text = response.read()
    except urllib.error.HTTPError as error:
        fail(f"{method} {path} failed with {error.code}: {error.read().decode(errors='replace')}")
    except OSError as error:
        fail(f"{method} {path} failed: {getattr(error, 'reason', error)}")
    return json.loads(text) if text else {}


# ── App Store Connect steps ─────────────────────────────────────────────────


def state(version):
    attributes = version["attributes"]
    return attributes.get("appVersionState") or attributes.get("appStoreState")


def released(existing):
    """The newest version that reached the App Store, or None before the first release on the platform."""
    shipped = [c["attributes"]["versionString"] for c in existing if state(c) in RELEASED]
    return max(shipped, key=lambda v: [int(part) for part in v.split(".")], default=None)


def matching(existing, version):
    return next((c for c in existing if c["attributes"]["versionString"] == version), None)


def find_app(bundle_id):
    apps = call("GET", f"/v1/apps?filter[bundleId]={bundle_id}")["data"]
    if not apps:
        fail(f"no app with bundle ID {bundle_id} in App Store Connect")
    return apps[0]["id"]


def versions(app, platform):
    return call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]={platform}&limit=200")["data"]


def find_build(app, platform, version, build):
    query = (f"/v1/builds?filter[app]={app}&filter[preReleaseVersion.platform]={platform}"
             f"&filter[preReleaseVersion.version]={version}&filter[version]={build}")
    found = call("GET", query)["data"]
    return found[0] if found else None


def wait_for_build(app, platform, version, build):
    deadline = time.time() + PROCESSING_LIMIT
    while True:
        found = find_build(app, platform, version, build)
        processing = found["attributes"]["processingState"] if found else "NOT_FOUND"
        print(f"Build {version} ({build}): {processing}")
        if processing == "VALID":
            return found["id"]
        if processing in {"FAILED", "INVALID"}:
            fail(f"Apple could not process build {build}: {processing}")
        if time.time() > deadline:
            fail(f"build {build} was not ready after 60 minutes. Run the submit step again later.")
        time.sleep(60)


def check_editable(candidate, version):
    if candidate and state(candidate) not in EDITABLE:
        fail(f"App Store version {version} is {state(candidate)}, so it cannot be submitted again")


def editable_version(app, platform, version, candidate):
    """The id of the version to submit. A new version gets the manual release type, because the owner releases each
    version by hand after approval. An existing version keeps its release type."""
    if candidate:
        print(f"Using App Store version {version} ({state(candidate)})")
        return candidate["id"]
    created = call("POST", "/v1/appStoreVersions", {
        "data": {"type": "appStoreVersions",
                 "attributes": {"platform": platform, "versionString": version, "releaseType": "MANUAL"},
                 "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
    print(f"Created App Store version {version} with manual release")
    return created["data"]["id"]


def attach_build(version_id, build_id, build):
    call("PATCH", f"/v1/appStoreVersions/{version_id}/relationships/build",
         {"data": {"type": "builds", "id": build_id}})
    print(f"Attached build {build}")


def set_whats_new(version_id, text):
    localizations = call("GET", f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations")["data"]
    for localization in localizations:
        if localization["attributes"]["locale"] == "en-US":
            call("PATCH", f"/v1/appStoreVersionLocalizations/{localization['id']}", {
                "data": {"type": "appStoreVersionLocalizations", "id": localization["id"],
                         "attributes": {"whatsNew": text}}})
            print("Set What's New")
            return
    fail("the version has no en-US localization")


def submit_for_review(app, platform, version_id):
    open_submissions = call("GET", f"/v1/reviewSubmissions?filter[app]={app}&filter[platform]={platform}"
                                   "&filter[state]=READY_FOR_REVIEW")["data"]
    if open_submissions:
        submission = open_submissions[0]["id"]
    else:
        submission = call("POST", "/v1/reviewSubmissions", {
            "data": {"type": "reviewSubmissions", "attributes": {"platform": platform},
                     "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]["id"]
    call("POST", "/v1/reviewSubmissionItems", {
        "data": {"type": "reviewSubmissionItems",
                 "relationships": {
                     "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission}},
                     "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}}}})
    call("PATCH", f"/v1/reviewSubmissions/{submission}", {
        "data": {"type": "reviewSubmissions", "id": submission, "attributes": {"submitted": True}}})
    print("Submitted for review. After Apple approves the version, release it by hand in App Store Connect.")


def read_whats_new(path):
    try:
        text = Path(path).read_text(encoding="utf-8").strip()
    except (OSError, UnicodeDecodeError) as error:
        fail(f"cannot read {path}: {error}")
    if not text:
        fail(f"{path} is empty")
    if len(text) > WHATS_NEW_LIMIT:
        fail(f"{path} has {len(text)} characters, but What's New allows {WHATS_NEW_LIMIT}")
    return text


def check(platform, bundle_id, version):
    app = find_app(bundle_id)
    existing = versions(app, platform)
    print(f"App {bundle_id}: {app}")
    for candidate in existing:
        print(f"  App Store version {candidate['attributes']['versionString']}: {state(candidate)}")
    candidate = matching(existing, version)
    if candidate is None:
        print(f"Version {version} does not exist yet. The submit makes it with manual release.")
    else:
        editable = "can" if state(candidate) in EDITABLE else "cannot"
        print(f"Version {version} is {state(candidate)}, so the submit {editable} use it.")
    since = released(existing)
    print(f"Newest released version: {since}" if since else
          "No released version yet, so the submit leaves What's New empty.")
    latest = call("GET", f"/v1/builds?filter[app]={app}&filter[preReleaseVersion.platform]={platform}"
                         "&sort=-uploadedDate&limit=1")["data"]
    if latest:
        print(f"Newest build: {latest[0]['attributes']['version']}, {latest[0]['attributes']['processingState']}")


def submit(platform, bundle_id, version, build, notes):
    text = read_whats_new(notes)
    app = find_app(bundle_id)
    existing = versions(app, platform)
    candidate = matching(existing, version)
    check_editable(candidate, version)
    build_id = wait_for_build(app, platform, version, build)
    version_id = editable_version(app, platform, version, candidate)
    attach_build(version_id, build_id, build)
    # Apple shows What's New only from the second version on a platform, and refuses it on the first.
    if released(existing):
        set_whats_new(version_id, text)
    else:
        print("Left What's New empty, because no version is released on this platform yet")
    submit_for_review(app, platform, version_id)


def main(argv=None):
    args = sys.argv[1:] if argv is None else argv
    if len(args) not in (4, 5) or (len(args) == 4 and args[3] != "--check"):
        sys.exit(__doc__)
    if args[0] not in PLATFORMS:
        fail(f"the platform is {args[0]!r}, not macos or ios")
    platform, bundle_id, version = PLATFORMS[args[0]], args[1], args[2]
    if not BUNDLE_ID.fullmatch(bundle_id):
        fail(f"{bundle_id!r} is not a bundle ID")
    if not VERSION.fullmatch(version):
        fail(f"the version {version!r} does not have the form MAJOR.MINOR.PATCH")
    if len(args) == 4:
        check(platform, bundle_id, version)
        return
    build, notes = args[3], args[4]
    if not BUILD.fullmatch(build):
        fail(f"the build number {build!r} is not one to three numbers with dots")
    submit(platform, bundle_id, version, build, notes)


if __name__ == "__main__":
    main()
