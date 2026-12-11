"""Tests of scripts/submit-appstore.py.

A fake App Store Connect replaces the call function and records each request, so nothing reaches Apple. The token
tests make a throwaway P-256 key with /usr/bin/openssl in a temporary folder.
"""

import base64
import contextlib
import importlib.util
import io
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPTS = Path(__file__).resolve().parent.parent
OPENSSL = "/usr/bin/openssl"
_spec = importlib.util.spec_from_file_location("submit_appstore", SCRIPTS / "submit-appstore.py")
submit = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(submit)


def raw_to_der(raw: bytes) -> bytes:
    def integer(value: bytes) -> bytes:
        value = value.lstrip(b"\0") or b"\0"
        if value[0] & 0x80:
            value = b"\0" + value
        return bytes([0x02, len(value)]) + value

    body = integer(raw[:32]) + integer(raw[32:])
    return bytes([0x30, len(body)]) + body


def unb64url(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def exit_message(test, function, *args):
    with test.assertRaises(SystemExit) as raised, contextlib.redirect_stdout(io.StringIO()):
        function(*args)
    return str(raised.exception.code)


class DerToRawTests(unittest.TestCase):
    def test_a_short_r_and_a_padded_s_become_32_bytes_each(self):
        s = bytes([0x80]) + bytes(range(1, 32))
        der = bytes([0x30, 3 + 2 + 33, 0x02, 0x01, 0x07, 0x02, 0x21, 0x00]) + s
        raw = submit.der_to_raw(der)
        self.assertEqual(len(raw), 64)
        self.assertEqual(raw[:32], bytes(31) + b"\x07")
        self.assertEqual(raw[32:], s)

    def test_bad_der_raises(self):
        good = bytes([0x30, 0x06, 0x02, 0x01, 0x01, 0x02, 0x01, 0x01])
        cases = {
            "not a sequence": b"\x31" + good[1:],
            "wrong length": bytes([0x30, 0x07]) + good[2:],
            "no integer tag": good[:5] + b"\x04" + good[6:],
            "cut short": bytes([0x30, 0x06, 0x02, 0x01, 0x01, 0x02, 0x02, 0x01]),
            "negative": good[:7] + b"\x81",
            "zero": good[:7] + b"\x00",
            "too long": bytes([0x30, 3 + 2 + 33, 0x02, 0x01, 0x01, 0x02, 0x21, 0x01]) + bytes(32),
            "trailing bytes": bytes([0x30, 0x08]) + good[2:] + b"\x05\x00",
            "empty": b"",
        }
        for name, der in cases.items():
            with self.subTest(name):
                with self.assertRaises(ValueError):
                    submit.der_to_raw(der)


@unittest.skipUnless(os.path.exists(OPENSSL), "the token tests need /usr/bin/openssl")
class TokenTests(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        self.key = self.folder / "AuthKey_TEST.p8"
        self.public = self.folder / "public.pem"
        ec = self.folder / "ec.pem"
        self.openssl("ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", ec)
        self.openssl("pkcs8", "-topk8", "-nocrypt", "-in", ec, "-out", self.key)
        self.openssl("ec", "-in", ec, "-pubout", "-out", self.public)

    def openssl(self, *args):
        return subprocess.run([OPENSSL, *map(str, args)], check=True, capture_output=True)

    def verify(self, data: bytes, raw: bytes) -> bool:
        (self.folder / "data").write_bytes(data)
        (self.folder / "sig.der").write_bytes(raw_to_der(raw))
        result = subprocess.run([OPENSSL, "dgst", "-sha256", "-verify", str(self.public), "-signature",
                                 str(self.folder / "sig.der"), str(self.folder / "data")], capture_output=True)
        return result.returncode == 0

    def test_many_signatures_convert_and_verify(self):
        for number in range(20):
            data = f"message {number}".encode()
            raw = submit.sign(data, str(self.key))
            self.assertEqual(len(raw), 64)
            self.assertTrue(self.verify(data, raw), number)
            self.assertFalse(self.verify(data + b"!", raw), number)

    def test_the_token_is_an_es256_jwt_that_openssl_verifies(self):
        values = {"ASC_KEY_ID": "TESTKEY123", "ASC_ISSUER_ID": "issuer-uuid", "ASC_KEY_PATH": str(self.key)}
        header, claims, signature = submit.token(values, now=1000).split(".")
        self.assertEqual(json.loads(unb64url(header)), {"alg": "ES256", "kid": "TESTKEY123", "typ": "JWT"})
        self.assertEqual(json.loads(unb64url(claims)),
                         {"iss": "issuer-uuid", "iat": 1000, "exp": 2200, "aud": "appstoreconnect-v1"})
        self.assertTrue(self.verify(f"{header}.{claims}".encode(), unb64url(signature)))

    def test_a_missing_or_wrong_key_stops_with_a_message(self):
        not_a_key = self.folder / "notes.txt"
        not_a_key.write_text("hello\n")
        rsa = self.folder / "rsa.pem"
        self.openssl("genrsa", "-out", rsa, "2048")
        cases = {self.folder / "missing.p8": "no key file at", not_a_key: "openssl could not sign with the key at",
                 rsa: "openssl wrote no ECDSA P-256 signature"}
        for path, message in cases.items():
            with self.subTest(path.name):
                text = exit_message(self, submit.sign, b"data", str(path))
                self.assertIn(message, text)
                self.assertIn(str(path), text)


class SettingsTests(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        self.file = self.folder / "appstore-api.local"

    def test_the_file_gives_the_values_and_the_default_key_path(self):
        self.file.write_text("# App Store Connect API key\nASC_KEY_ID = ABC123\nASC_ISSUER_ID=issuer\nOTHER=x\n")
        values = submit.read_settings(self.file, {})
        self.assertEqual(values["ASC_KEY_ID"], "ABC123")
        self.assertEqual(values["ASC_ISSUER_ID"], "issuer")
        self.assertEqual(values["ASC_KEY_PATH"],
                         str(Path.home() / ".appstoreconnect/private_keys/AuthKey_ABC123.p8"))

    def test_the_environment_overrides_the_file(self):
        self.file.write_text("ASC_KEY_ID=FILEKEY\nASC_ISSUER_ID=file-issuer\nASC_KEY_PATH=/file/key.p8\n")
        env = {"ASC_KEY_ID": "ENVKEY", "ASC_KEY_PATH": "/env/key.p8"}
        values = submit.read_settings(self.file, env)
        self.assertEqual(values, {"ASC_KEY_ID": "ENVKEY", "ASC_ISSUER_ID": "file-issuer", "ASC_KEY_PATH": "/env/key.p8"})

    def test_the_environment_alone_is_enough(self):
        values = submit.read_settings(self.file, {"ASC_KEY_ID": "K", "ASC_ISSUER_ID": "I", "ASC_KEY_PATH": "/k.p8"})
        self.assertEqual(values["ASC_KEY_PATH"], "/k.p8")

    def test_a_missing_value_names_the_file_and_the_value(self):
        self.file.write_text("ASC_KEY_ID=ABC123\n")
        text = exit_message(self, submit.read_settings, self.file, {})
        self.assertIn(f"no ASC_ISSUER_ID. Write the line ASC_ISSUER_ID=<value> in {self.file}.", text)

    def test_a_missing_file_says_so(self):
        text = exit_message(self, submit.read_settings, self.file, {"ASC_ISSUER_ID": "I"})
        self.assertIn(f"no ASC_KEY_ID. Write the line ASC_KEY_ID=<value> in {self.file}, which does not exist.", text)


class FakeConnect:
    """Answers the requests of the submit script from a small App Store Connect state, and records each one."""

    def __init__(self, versions=(), processing="VALID"):
        self.versions = [{"id": f"v-{v}", "attributes": {"versionString": v, "appVersionState": s}}
                         for v, s in versions]
        self.processing = processing
        self.requests = []

    def __call__(self, method, path, body=None):
        self.requests.append((method, path, body))
        route, _, query = path.partition("?")
        if (method, route) == ("GET", "/v1/apps"):
            return {"data": [{"id": "app1"}] if "filter[bundleId]=app.tunerr.Tunerr" in query else []}
        if (method, route) == ("GET", "/v1/apps/app1/appStoreVersions"):
            return {"data": self.versions}
        if (method, route) == ("GET", "/v1/builds"):
            return {"data": [{"id": "build1", "attributes": {"version": "2", "processingState": self.processing}}]}
        if (method, route) == ("POST", "/v1/appStoreVersions"):
            return {"data": {"id": "v-new"}}
        if method == "GET" and route.endswith("/appStoreVersionLocalizations"):
            return {"data": [{"id": "loc-fr", "attributes": {"locale": "fr-FR"}},
                             {"id": "loc-en", "attributes": {"locale": "en-US"}}]}
        if (method, route) == ("GET", "/v1/reviewSubmissions"):
            return {"data": []}
        if (method, route) == ("POST", "/v1/reviewSubmissions"):
            return {"data": {"id": "sub1"}}
        if method in ("PATCH", "POST"):
            return {}
        raise AssertionError(f"unexpected request {method} {path}")

    def writes(self):
        return [(method, path, body) for method, path, body in self.requests if method != "GET"]

    def write(self, method, route):
        return next(body for m, path, body in self.writes() if m == method and path.split("?")[0] == route)


class SubmitTests(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        self.notes = self.folder / "1.1.0.md"
        self.notes.write_text("\nTunerr has a new Scene.\n\n")
        sleep = mock.patch.object(submit.time, "sleep")
        sleep.start()
        self.addCleanup(sleep.stop)

    def run_main(self, fake, *args):
        with mock.patch.object(submit, "call", fake), contextlib.redirect_stdout(io.StringIO()) as out:
            submit.main(list(args))
        return out.getvalue()

    def submit_args(self):
        return "macos", "app.tunerr.Tunerr", "1.1.0", "2", str(self.notes)

    def assertSubmitted(self, fake, version_id):
        self.assertEqual(fake.write("PATCH", f"/v1/appStoreVersions/{version_id}/relationships/build"),
                         {"data": {"type": "builds", "id": "build1"}})
        item = fake.write("POST", "/v1/reviewSubmissionItems")["data"]["relationships"]
        self.assertEqual(item["appStoreVersion"]["data"]["id"], version_id)
        self.assertEqual(item["reviewSubmission"]["data"]["id"], "sub1")
        self.assertEqual(fake.write("PATCH", "/v1/reviewSubmissions/sub1")["data"]["attributes"], {"submitted": True})
        self.assertEqual(fake.writes()[-1][0:2], ("PATCH", "/v1/reviewSubmissions/sub1"))

    def test_a_new_version_gets_the_manual_release_type(self):
        fake = FakeConnect(versions=[("1.0.0", "READY_FOR_DISTRIBUTION")])
        output = self.run_main(fake, *self.submit_args())
        created = fake.write("POST", "/v1/appStoreVersions")["data"]
        self.assertEqual(created["attributes"], {"platform": "MAC_OS", "versionString": "1.1.0", "releaseType": "MANUAL"})
        self.assertEqual(created["relationships"]["app"]["data"]["id"], "app1")
        self.assertSubmitted(fake, "v-new")
        self.assertEqual(fake.write("POST", "/v1/reviewSubmissions")["data"]["attributes"], {"platform": "MAC_OS"})
        self.assertIn("release it by hand", output)

    def test_the_requests_ask_for_the_platform(self):
        fake = FakeConnect()
        self.run_main(fake, *self.submit_args())
        gets = [path for method, path, _ in fake.requests if method == "GET"]
        self.assertIn("/v1/apps/app1/appStoreVersions?filter[platform]=MAC_OS&limit=200", gets)
        self.assertTrue(any("filter[preReleaseVersion.platform]=MAC_OS" in path and "filter[version]=2" in path
                            for path in gets), gets)

    def test_ios_maps_to_the_ios_platform(self):
        fake = FakeConnect()
        self.run_main(fake, "ios", "app.tunerr.Tunerr", "1.1.0", "2", str(self.notes))
        self.assertEqual(fake.write("POST", "/v1/appStoreVersions")["data"]["attributes"]["platform"], "IOS")

    def test_an_existing_editable_version_is_reused_with_its_release_type(self):
        fake = FakeConnect(versions=[("1.0.0", "READY_FOR_SALE"), ("1.1.0", "PREPARE_FOR_SUBMISSION")])
        self.run_main(fake, *self.submit_args())
        self.assertFalse(any(path.startswith("/v1/appStoreVersions") and method == "POST"
                             for method, path, _ in fake.writes()))
        self.assertFalse(any(path == "/v1/appStoreVersions/v-1.1.0" for _, path, _ in fake.writes()))
        self.assertSubmitted(fake, "v-1.1.0")

    def test_a_released_or_waiting_version_stops_before_any_write(self):
        for version_state in ("READY_FOR_DISTRIBUTION", "WAITING_FOR_REVIEW"):
            with self.subTest(version_state):
                fake = FakeConnect(versions=[("1.1.0", version_state)])
                with mock.patch.object(submit, "call", fake):
                    text = exit_message(self, submit.main, list(self.submit_args()))
                self.assertIn(f"App Store version 1.1.0 is {version_state}, so it cannot be submitted again", text)
                self.assertEqual(fake.writes(), [])

    def test_whats_new_is_the_stripped_notes_file_in_en_us(self):
        fake = FakeConnect(versions=[("1.0.0", "READY_FOR_DISTRIBUTION")])
        self.run_main(fake, *self.submit_args())
        self.assertEqual(fake.write("PATCH", "/v1/appStoreVersionLocalizations/loc-en")["data"]["attributes"],
                         {"whatsNew": "Tunerr has a new Scene."})

    def test_the_first_version_on_the_platform_leaves_whats_new_empty(self):
        fake = FakeConnect()
        output = self.run_main(fake, *self.submit_args())
        self.assertFalse(any("appStoreVersionLocalizations" in path for _, path, _ in fake.requests))
        self.assertIn("Left What's New empty", output)
        self.assertSubmitted(fake, "v-new")

    def test_bad_notes_stop_before_any_request(self):
        cases = {"empty": (" \n\n", "is empty"), "too long": ("x" * 4001, "has 4001 characters"),
                 "missing": (None, "cannot read")}
        for name, (text, message) in cases.items():
            with self.subTest(name):
                if text is None:
                    self.notes.unlink(missing_ok=True)
                else:
                    self.notes.write_text(text)
                fake = FakeConnect()
                with mock.patch.object(submit, "call", fake):
                    self.assertIn(message, exit_message(self, submit.main, list(self.submit_args())))
                self.assertEqual(fake.requests, [])

    def test_4000_characters_are_allowed(self):
        self.notes.write_text("x" * 4000)
        fake = FakeConnect(versions=[("1.0.0", "READY_FOR_DISTRIBUTION")])
        self.run_main(fake, *self.submit_args())
        self.assertEqual(len(fake.write("PATCH", "/v1/appStoreVersionLocalizations/loc-en")["data"]["attributes"]
                             ["whatsNew"]), 4000)

    def test_a_failed_build_stops_before_any_write(self):
        fake = FakeConnect(processing="INVALID")
        with mock.patch.object(submit, "call", fake):
            self.assertIn("Apple could not process build 2: INVALID",
                          exit_message(self, submit.main, list(self.submit_args())))
        self.assertEqual(fake.writes(), [])

    def test_an_unknown_bundle_id_stops(self):
        fake = FakeConnect()
        with mock.patch.object(submit, "call", fake):
            text = exit_message(self, submit.main, ["macos", "app.example.Other", "1.1.0", "2", str(self.notes)])
        self.assertIn("no app with bundle ID app.example.Other", text)

    def test_check_makes_no_write_request(self):
        fake = FakeConnect(versions=[("1.0.0", "READY_FOR_DISTRIBUTION"), ("1.1.0", "PREPARE_FOR_SUBMISSION")])
        output = self.run_main(fake, "macos", "app.tunerr.Tunerr", "1.1.0", "--check")
        self.assertEqual(fake.writes(), [])
        self.assertIn("App Store version 1.1.0: PREPARE_FOR_SUBMISSION", output)
        self.assertIn("Newest build: 2, VALID", output)

    def test_bad_arguments_stop_before_any_request(self):
        cases = {
            "platform": (["tvos", "app.tunerr.Tunerr", "1.1.0", "--check"], "not macos or ios"),
            "bundle id": (["macos", "app&x=1", "1.1.0", "--check"], "is not a bundle ID"),
            "version": (["macos", "app.tunerr.Tunerr", "1.1", "--check"], "MAJOR.MINOR.PATCH"),
            "build": (["macos", "app.tunerr.Tunerr", "1.1.0", "2&x", str(self.notes)], "is not one to three numbers"),
            "count": (["macos", "app.tunerr.Tunerr", "1.1.0"], "Usage:"),
            "check flag": (["macos", "app.tunerr.Tunerr", "1.1.0", "--chek"], "Usage:"),
        }
        for name, (args, message) in cases.items():
            with self.subTest(name):
                fake = FakeConnect()
                with mock.patch.object(submit, "call", fake):
                    self.assertIn(message, exit_message(self, submit.main, args))
                self.assertEqual(fake.requests, [])


if __name__ == "__main__":
    unittest.main()
