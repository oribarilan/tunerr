#!/usr/bin/env python3
"""Copy the recordings of the nine recorded scenes from the private repo into Resources/Audio/.

Usage: python3 -I scripts/fetch-recordings.py [--check | --update-manifest]

scripts/recordings.json names the private repo, the pinned commit, and each file with its size and SHA-256. The private
checkout is TUNERR_PRIVATE_DIR when it is set, or else .private/ of the main checkout, also from a linked worktree. The
script clones the private repo there when the folder is missing. It reads the files from the pinned commit's objects,
so the working tree of the private checkout never moves. It copies only the files that are missing or differ, and
removes the files in a recorded folder that the manifest does not name.

--check reads no network and changes no file. It fails when a recorded file is missing, differs, or is not in the
manifest. --update-manifest (owner only) pins the private checkout's HEAD and writes each file of its Audio/.

Exit codes: 0 success, 3 no access to the private repo, 1 any other failure. Git never prompts for a password.
"""

import argparse
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import tarfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from recorded_scenes import recorded_scenes  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
MANIFEST = REPO / "scripts" / "recordings.json"
RESOURCES = REPO / "Resources"
NO_ACCESS = (
    "Repository not found",
    "Permission denied (publickey)",
    "Authentication failed",
    "could not read Username",
    "terminal prompts disabled",
)
NO_ACCESS_MESSAGE = """\
fetch-recordings.py: no access to the private repo {repo}.
The recordings of the nine recorded scenes are other people's work, so they live in a private repo. Both apps build
and run without them: the nine recorded scenes are then hidden, and the six music scenes and Noise work as usual."""
# No password prompt, no askpass program, no SSH passphrase prompt and no Git Credential Manager window: without stored
# credentials, git fails at once.
GIT_ENV = {
    **os.environ,
    "GIT_TERMINAL_PROMPT": "0",
    "GIT_ASKPASS": "",
    "GIT_SSH_COMMAND": "ssh -o BatchMode=yes",
    "GCM_INTERACTIVE": "never",
}


def fail(message, code=1):
    print(f"fetch-recordings.py: {message}", file=sys.stderr)
    sys.exit(code)


def git(*args, check=True):
    result = subprocess.run(["git", *args], env=GIT_ENV, capture_output=True)
    if check and result.returncode != 0:
        fail(f"git {' '.join(args)} failed: {result.stderr.decode(errors='replace').strip()}")
    return result


def remote_git(manifest, *args):
    """A git call that reaches the private repo. No access exits with 3; any other failure returns the result."""
    result = git(*args, check=False)
    error = result.stderr.decode(errors="replace")
    if result.returncode != 0 and any(sign in error for sign in NO_ACCESS):
        print(NO_ACCESS_MESSAGE.format(repo=manifest["repo"]), file=sys.stderr)
        print(f"git said: {error.strip()}", file=sys.stderr)
        sys.exit(3)
    return result


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def private_checkout():
    if folder := os.environ.get("TUNERR_PRIVATE_DIR"):
        return Path(folder)
    # Ignored files exist only in the main checkout, which git worktree list names first.
    result = git("-C", str(REPO), "worktree", "list", "--porcelain", check=False)
    if result.returncode != 0:
        fail(f"{REPO} is not a git checkout, so the main checkout's .private/ is unknown. Set TUNERR_PRIVATE_DIR.")
    porcelain = result.stdout.decode()
    return Path(porcelain.splitlines()[0].removeprefix("worktree ")) / ".private"


def compare(manifest):
    """The manifest paths that are missing or differ in Resources/, and the files in a recorded folder it does not
    name."""
    entries = {entry["path"]: entry for entry in manifest["files"]}
    missing, differ, extra = [], [], []
    for path, entry in entries.items():
        file = RESOURCES / path
        if not file.is_file():
            missing.append(path)
        elif file.stat().st_size != entry["size"] or sha256(file.read_bytes()) != entry["sha256"]:
            differ.append(path)
    for folder in sorted({path.rsplit("/", 1)[0] for path in entries}):
        for file in sorted((RESOURCES / folder).rglob("*")):
            path = file.relative_to(RESOURCES).as_posix()
            if (file.is_file() or file.is_symlink()) and path not in entries:
                extra.append(path)
    return missing, differ, extra


def audio_at(checkout, commit):
    """Each file of Audio/ at the commit, read from git objects."""
    archive = git("-C", str(checkout), "archive", "--format=tar", commit, "--", "Audio").stdout
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        return {member.name: tar.extractfile(member).read() for member in tar.getmembers() if member.isfile()}


def has_commit(checkout, commit):
    return git("-C", str(checkout), "cat-file", "-e", f"{commit}^{{commit}}", check=False).returncode == 0


def pinned_audio(manifest):
    """Audio/ of the pinned commit. Clones the private repo, or fetches the commit, when needed."""
    commit = manifest["commit"]
    if not commit:
        fail("scripts/recordings.json pins no commit of the private repo yet")
    checkout = private_checkout()
    if not checkout.exists():
        print(f"Cloning {manifest['repo']} into {checkout}")
        result = remote_git(manifest, "clone", "--quiet", manifest["repo"], str(checkout))
        if result.returncode != 0:
            fail(f"git clone failed: {result.stderr.decode(errors='replace').strip()}")
    if not has_commit(checkout, commit):
        # A fetch by SHA first; a server that refuses it gets a full fetch.
        if remote_git(manifest, "-C", str(checkout), "fetch", "--quiet", "origin", commit).returncode != 0:
            result = remote_git(manifest, "-C", str(checkout), "fetch", "--quiet", "origin")
            if result.returncode != 0:
                fail(f"git fetch failed: {result.stderr.decode(errors='replace').strip()}")
        if not has_commit(checkout, commit):
            fail(f"the private repo has no commit {commit}")
    return audio_at(checkout, commit)


def fetch(manifest):
    missing, differ, extra = compare(manifest)
    if missing or differ:
        audio = pinned_audio(manifest)
        entries = {entry["path"]: entry for entry in manifest["files"]}
        for path in missing + differ:
            data = audio.get(path)
            if data is None or len(data) != entries[path]["size"] or sha256(data) != entries[path]["sha256"]:
                fail(f"{path} of commit {manifest['commit']} does not agree with scripts/recordings.json")
            file = RESOURCES / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_bytes(data)
            print(f"{'copied' if path in missing else 'replaced'} {path}")
    # Only after a fetch that succeeded, so a failed fetch changes no file.
    for path in extra:
        (RESOURCES / path).unlink()
        print(f"removed {path}")
    if missing or differ or extra:
        print(f"Copied {len(missing)}, replaced {len(differ)} and removed {len(extra)} files.")
    else:
        print("All recordings agree with the manifest.")


def check(manifest):
    missing, differ, extra = compare(manifest)
    for label, paths in (("missing", missing), ("differs from the manifest", differ), ("not in the manifest", extra)):
        for path in paths:
            print(f"Resources/{path}: {label}")
    if missing or differ or extra:
        fail("the recordings do not agree with scripts/recordings.json. Run python3 -I scripts/fetch-recordings.py.")
    print("All recordings agree with the manifest.")


def load_manifest():
    """The manifest, after a check that each path is a file right in a recorded scene's folder, so no entry can reach
    outside Resources/Audio/<recorded scene>/."""
    manifest = json.loads(MANIFEST.read_text())
    folders = "|".join(re.escape(scene) for scene in recorded_scenes(REPO))
    allowed = re.compile(rf"Audio/(?:{folders})/(?!\.\.?$)[^/]+")
    for entry in manifest["files"]:
        if not allowed.fullmatch(entry["path"]):
            fail(f"scripts/recordings.json names {entry['path']}, which is not a file in a recorded scene's folder")
    return manifest


def write_manifest(manifest):
    head = "".join(f" {json.dumps(key)}: {json.dumps(manifest[key])},\n" for key in ("repo", "commit"))
    files = ",\n".join(f"  {json.dumps(entry)}" for entry in manifest["files"])
    MANIFEST.write_text("{\n" + head + ' "files": [\n' + files + "\n ]\n}\n")


def update_manifest(manifest):
    checkout = private_checkout()
    if not checkout.is_dir():
        fail(f"no private checkout at {checkout}")
    if git("-C", str(checkout), "status", "--porcelain", "--", "Audio").stdout.strip():
        fail(f"Audio/ in {checkout} has uncommitted changes. Commit them first.")
    commit = git("-C", str(checkout), "rev-parse", "HEAD").stdout.decode().strip()
    audio = audio_at(checkout, commit)
    files = [{"path": path, "size": len(data), "sha256": sha256(data)} for path, data in sorted(audio.items())]
    write_manifest({"repo": manifest["repo"], "commit": commit, "files": files})
    print(f"Pinned commit {commit} with {len(files)} files in scripts/recordings.json.")


def main():
    parser = argparse.ArgumentParser(prog="fetch-recordings.py", description="Copy the recordings into Resources/Audio/.")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="check the files with no network and no change")
    mode.add_argument("--update-manifest", action="store_true", help="pin the private checkout's HEAD (owner only)")
    try:
        args = parser.parse_args()
    except SystemExit as exit:
        sys.exit(0 if exit.code == 0 else 1)
    manifest = load_manifest()
    if args.check:
        check(manifest)
    elif args.update_manifest:
        update_manifest(manifest)
    else:
        fetch(manifest)


if __name__ == "__main__":
    main()
