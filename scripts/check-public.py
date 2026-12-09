#!/usr/bin/env python3
"""The pre-publish scan. Run it through scripts/check-public.sh, which lists the modes.

Each commit is read from git objects, so ignored files in the working tree play no part, and a file that one commit adds
and a later one removes is still found. Only the files that a commit adds or changes are checked, so a finding is named
once, at the commit that brought it in. Commit messages and annotated tag messages are checked too. Findings name the
check, never the matched text, so CI logs stay clean.
"""

import argparse
import hashlib
import json
import os
import pwd
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from recorded_scenes import recorded_scenes  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
PUBLIC_REMOTE = re.compile(r"[:/]oribarilan/tunerr(?:\.git)?/?$", re.IGNORECASE)
SIGNING_FILE = "Config/Signing.local.xcconfig"
PATTERN_FILE = "Config/private-patterns.local"
# The links that scripts/link-private.sh makes into .private/. git sees a link as a file, so .gitignore must ignore
# each name as a file.
PRIVATE_LINKS = [
    "research",
    "showcases",
    "prototypes/README.md",
    "prototypes/scenes",
    "prototypes/forest",
    "prototypes/horizon-swiftui",
    "prototypes/mac-scroll",
    "prototypes/mac-scroll-earlier",
    "prototypes/engine",
    "prototypes/hub",
    "prototypes/assessment",
]
AUDIO_TYPES = (".mp3", ".wav", ".aif", ".aiff", ".flac", ".ogg", ".caf", ".m4a", ".aac", ".mp4", ".opus")
KEY_TYPES = (".p8", ".p12", ".cer", ".mobileprovision", ".provisionprofile")
ARCHIVE_TYPES = (".zip", ".tar", ".gz", ".tgz", ".bz2", ".xz", ".7z", ".rar", ".dmg")
# File names that .gitignore must not hide in a public folder, the music file types included.
SAMPLE_NAMES = ["README.md", "file.swift", "file.json", "file.py", "file.sh", "file.html", "file.caf", "file.m4a"]
NOREPLY = ("@users.noreply.github.com", "noreply@github.com")
# A real path segment. A placeholder such as <name> does not start with a letter or digit, so it is not a finding.
SEGMENT = r"[A-Za-z0-9][A-Za-z0-9._-]*"
SYMLINK = "120000"
# The path of an allow entry that exempts the path findings of a commit's message, such as a merge message GitHub wrote.
MESSAGE_ENTRY = "commit-message"
GITLINK = "160000"


def fail(message, code=2):
    print(f"check-public: error: {message}", file=sys.stderr)
    sys.exit(code)


def git(*args, input=None, check=True):
    result = subprocess.run(["git", "-C", str(ROOT), *args], input=input, capture_output=True)
    if check and result.returncode != 0:
        fail(f"git {' '.join(args)} failed: {result.stderr.decode(errors='replace').strip()}")
    return result


def rule_lines(path):
    lines = (line.strip() for line in path.read_text().splitlines())
    return [line for line in lines if line and not line.startswith("#")]


class Rules:
    """The committed rule files, read from the working tree of this checkout."""

    def __init__(self):
        entries = rule_lines(SCRIPTS / "public-paths.txt")
        self.entries = entries
        self.folders = tuple(entry for entry in entries if entry.endswith("/"))
        self.files = {entry for entry in entries if not entry.endswith("/")}
        self.music = tuple(folder for folder in self.folders if folder.startswith("Resources/Audio/"))
        self.recorded = tuple(f"Resources/Audio/{scene}/" for scene in recorded_scenes(ROOT))
        manifest_path = SCRIPTS / "recordings.json"
        if not manifest_path.is_file():
            fail("scripts/recordings.json is missing; the scan needs it to find the recordings")
        manifest = json.loads(manifest_path.read_text())["files"]
        for entry in manifest:
            if not ("Resources/" + entry["path"]).startswith(self.recorded):
                fail(f"scripts/recordings.json names {entry['path']}, which is not in a recorded scene's folder")
        named = {"Resources/" + entry["path"].rsplit("/", 1)[0] + "/" for entry in manifest}
        if unnamed := sorted(set(self.recorded) - named):
            fail(f"the recorded scenes {', '.join(unnamed)} have no files in scripts/recordings.json")
        self.hashes = {entry["sha256"] for entry in manifest}
        self.allowed = set()
        allow = SCRIPTS / "check-public.allow"
        for line in rule_lines(allow) if allow.is_file() else []:
            sha, _, path = line.partition(" ")
            if not re.fullmatch(r"[0-9a-f]{40}", sha) or not path:
                fail(f"scripts/check-public.allow: '{line}' is not '<full commit sha> <path>'")
            self.allowed.add((sha, path.strip()))

    def public(self, path):
        return path in self.files or path.startswith(self.folders)

    def file_findings(self, path, mode):
        """The findings that come from a path and its mode alone."""
        name = path.rsplit("/", 1)[-1].lower()
        findings = []
        if mode == SYMLINK:
            findings.append("a tracked symbolic link")
        if not self.public(path):
            findings.append("a path outside scripts/public-paths.txt")
        if path.startswith(self.recorded):
            findings.append("a file in a recorded folder")
        if name.endswith(KEY_TYPES) or ".keychain" in name or name.startswith(".env"):
            findings.append("a key, certificate, profile or environment file")
        if name.endswith(AUDIO_TYPES) and not path.startswith(self.music):
            findings.append("an audio file outside the music folders")
        if name.endswith(ARCHIVE_TYPES) and path not in self.files:
            findings.append("an archive that scripts/public-paths.txt does not name")
        return findings


class Patterns:
    """The text checks. A literal finding is never exempt; a path finding can be exempt in scripts/check-public.allow."""

    def __init__(self, literals, emails=()):
        self.literals = [(label, re.compile(re.escape(text), re.IGNORECASE)) for label, text in literals if text]
        self.emails = [(label, re.compile(re.escape(text), re.IGNORECASE)) for label, text in emails if text]
        login = pwd.getpwuid(os.getuid()).pw_name
        home = os.environ.get("HOME", "").rstrip("/")
        # The paths of this account, which binary files are checked for too.
        account = [
            ("a home folder path of this account", re.escape(f"/Users/{login}/")),
            ("a home folder path of this account", re.escape(f"/home/{login}/")),
            ("a flattened home folder path of this account", re.escape(f"-Users-{login}-")),
        ]
        if home:
            account.insert(0, ("the home folder path", re.escape(home) + r"(?![A-Za-z0-9._-])"))
        generic = [
            ("a home folder path", rf"(?<![A-Za-z0-9])/(?:Users|home)/(?!Shared(?![A-Za-z0-9._-])){SEGMENT}"),
            ("a flattened home folder path", r"(?<![A-Za-z0-9])-Users-[A-Za-z0-9][A-Za-z0-9._]*-"),
            ("an agent temporary folder path", r"(?:/private)?/tmp/claude-[0-9]"),
            ("a /var/folders path", rf"/var/folders/{SEGMENT}"),
            ("a home folder path with ~", r"~/\.?[A-Za-z]"),
        ]
        self.account = [(label, re.compile(pattern)) for label, pattern in account]
        self.generic = [(label, re.compile(pattern)) for label, pattern in generic]

    def line_findings(self, line, emails=True, generic=True):
        """(label, exemptable) of the first check that the line fails, or None."""
        literals = self.literals + (self.emails if emails else [])
        literal = next((label for label, pattern in literals if pattern.search(line)), None)
        if literal:
            return literal, False
        paths = self.account + (self.generic if generic else [])
        path = next((label for label, pattern in paths if pattern.search(line)), None)
        return (path, True) if path else None

    def text_findings(self, text, emails=True):
        """(line number, label, exemptable) for each line with a finding."""
        found = []
        for number, line in enumerate(text.splitlines(), start=1):
            if finding := self.line_findings(line, emails=emails):
                found.append((number, *finding))
        return found

    def findings(self, data):
        """(line number or None, label, exemptable) for a file's content. UTF-16 text with a byte order mark is
        decoded. Other content with a NUL byte is binary: its bytes are read as Latin-1, and as UTF-16LE and UTF-16BE
        from an even and an odd offset, which finds UTF-16 without a byte order mark, as in a binary plist. Binary
        content is checked for the literals and this account's paths only, so random bytes do not match the generic
        patterns."""
        if data.startswith((b"\xff\xfe", b"\xfe\xff")):
            return self.text_findings(data.decode("utf-16", errors="replace"))
        if b"\0" in data[:8000]:
            texts = [data.decode("latin-1")] + [
                data[offset:].decode(encoding, errors="replace")
                for encoding in ("utf-16-le", "utf-16-be") for offset in (0, 1)]
            labels = []
            for label, pattern in self.literals + self.emails + self.account:
                if any(pattern.search(text) for text in texts) and label not in labels:
                    labels.append(label)
            return [(None, label, False) for label in labels]
        return self.text_findings(data.decode("utf-8", errors="replace"))


class LocalData:
    """The strings that only the owner's main checkout knows, and what is missing for the checks that use them."""

    def __init__(self):
        porcelain = git("worktree", "list", "--porcelain").stdout.decode()
        main = Path(porcelain.splitlines()[0].removeprefix("worktree "))
        self.missing = []
        self.literals = []
        self.emails = []
        if not shutil.which("gitleaks"):
            self.missing.append("gitleaks (brew install gitleaks)")
        email = git("config", "user.email", check=False).stdout.decode().strip()
        self.email = email or None
        if email:
            self.emails.append(("the email from git config user.email", email))
        else:
            self.missing.append("git config user.email")
        signing = main / SIGNING_FILE
        teams = []
        if signing.is_file():
            teams = re.findall(r"^\s*DEVELOPMENT_TEAM(?:\[[^\]]*\])*\s*=\s*(\S+)", signing.read_text(), re.MULTILINE)
            if not teams:
                self.missing.append(f"DEVELOPMENT_TEAM in {SIGNING_FILE} of the main checkout {main}")
        else:
            self.missing.append(f"{SIGNING_FILE} in the main checkout {main}")
        self.literals += [("the team id", team) for team in teams]
        patterns = main / PATTERN_FILE
        if patterns.is_file():
            self.literals += [("a string from " + PATTERN_FILE, text) for text in rule_lines(patterns)]
        else:
            self.missing.append(f"{PATTERN_FILE} in the main checkout {main}")

    @property
    def gitleaks(self):
        return not any(item.startswith("gitleaks") for item in self.missing)

    def require(self, why):
        if self.missing:
            fail(f"{why} needs every local check, and these are missing:\n  " + "\n  ".join(self.missing))

    def report_skipped(self):
        for item in self.missing:
            print(f"check-public: skipped the checks that need {item}")


def history_emails():
    out = git("log", "--all", "--format=%ae%n%ce").stdout.decode()
    emails = {line.strip().lower() for line in out.splitlines() if line.strip()}
    return sorted(email for email in emails if not email.endswith(NOREPLY))


def commit_list(revisions):
    """The commits of the revisions, parents first, each with its committer email."""
    out = git("rev-list", "--reverse", "--topo-order", "--format=%ce", *revisions).stdout.decode()
    lines = out.splitlines()
    return [(lines[i].removeprefix("commit "), lines[i + 1]) for i in range(0, len(lines) - 1, 2)]


def changed_entries(commit):
    """(path, mode, blob) for each file that the commit adds or changes. A merge lists only what differs from every
    parent; the rest was checked in the parent's own commit or is on the remote already."""
    out = git("diff-tree", "-r", "-z", "--root", "-c", "--no-commit-id", "--raw", commit).stdout
    parts = out.split(b"\0")
    entries = []
    for meta, path in zip(parts[0::2], parts[1::2]):
        text = meta.decode()
        parents = len(text) - len(text.lstrip(":"))
        tokens = text.lstrip(":").split()
        mode, blob = tokens[parents], tokens[2 * parents + 1]
        if mode != "000000":
            entries.append((path.decode("utf-8", errors="surrogateescape"), mode, blob))
    return entries


def read_objects(names):
    """The content of each object, read in one git cat-file process."""
    contents = {}
    process = subprocess.Popen(
        ["git", "-C", str(ROOT), "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    for name in names:
        process.stdin.write(f"{name}\n".encode())
        process.stdin.flush()
        header = process.stdout.readline().split()
        if len(header) != 3:
            fail(f"git cat-file could not read {name}")
        contents[name] = process.stdout.read(int(header[2]))
        process.stdout.read(1)
    process.stdin.close()
    process.wait()
    return contents


def message_of(obj):
    """The message of a commit or tag object: the text after its headers."""
    return obj.partition(b"\n\n")[2].decode("utf-8", errors="replace")


def gitignore_findings(tip, rules):
    """The tip's .gitignore must ignore every recorded folder, the private checkout, the local files and every link
    name, and must not ignore a file in a public path."""
    result = git("show", f"{tip}:.gitignore", check=False)
    if result.returncode != 0:
        return [f"{tip} .gitignore: missing"]
    must_ignore = [folder + "manifest.json" for folder in rules.recorded]
    must_ignore += [".private/README.md", SIGNING_FILE, PATTERN_FILE] + PRIVATE_LINKS
    must_keep = [entry + name for entry in rules.folders for name in SAMPLE_NAMES] + sorted(rules.files)
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(["git", "init", "-q", folder], check=True)
        Path(folder, ".gitignore").write_bytes(result.stdout)
        check = subprocess.run(
            ["git", "-C", folder, "-c", "core.excludesFile=/dev/null", "check-ignore", "--no-index", "--stdin"],
            input="\n".join(must_ignore + must_keep).encode(), capture_output=True)
    ignored = set(check.stdout.decode().splitlines())
    findings = [f"{tip} .gitignore: does not ignore {path}" for path in must_ignore if path not in ignored]
    findings += [f"{tip} .gitignore: ignores the public path {path}" for path in must_keep if path in ignored]
    return findings


def scan_commits(commits, tips, tags, rules, patterns, user_email):
    """`tips` are the commits whose .gitignore is checked; `tags` are annotated tag objects whose messages are checked.
    The email literal is not checked in messages, because sign-off lines carry it as public metadata."""
    findings = []
    entries = {commit: changed_entries(commit) for commit, _ in commits}
    blobs = {blob for changed in entries.values() for _, mode, blob in changed if mode not in (SYMLINK, GITLINK)}
    contents = read_objects(sorted(blobs))
    hashes = {blob: hashlib.sha256(data).hexdigest() for blob, data in contents.items()}
    text_findings = {blob: patterns.findings(data) for blob, data in contents.items()}
    messages = read_objects([commit for commit, _ in commits] + tags)
    for commit, committer in commits:
        if user_email and committer.lower() != user_email.lower():
            print(f"check-public: warning: {commit} has the committer email {committer}, not git config user.email")
        message_exempt = (commit, MESSAGE_ENTRY) in rules.allowed
        for number, label, exemptable in patterns.text_findings(message_of(messages[commit]), emails=False):
            if not (exemptable and message_exempt):
                findings.append(f"{commit} commit message:{number}: {label}")
        for path, mode, blob in entries[commit]:
            exempt = (commit, path) in rules.allowed
            findings += [f"{commit} {path}: {finding}" for finding in rules.file_findings(path, mode)]
            if (name := patterns.line_findings(path)) and not (name[1] and exempt):
                findings.append(f"{commit} {path}: {name[0]} in the file name")
            if blob not in contents:
                continue
            if hashes[blob] in rules.hashes:
                findings.append(f"{commit} {path}: a recording from scripts/recordings.json")
            for number, label, exemptable in text_findings[blob]:
                if not (exemptable and exempt):
                    findings.append(f"{commit} {path}{'' if number is None else f':{number}'}: {label}")
    for tag in tags:
        for number, label, _ in patterns.text_findings(message_of(messages[tag]), emails=False):
            findings.append(f"{tag} tag message:{number}: {label}")
    for tip in tips:
        findings += gitignore_findings(tip, rules)
    return findings


def run_gitleaks(*args):
    # --ignore-gitleaks-allow: an inline gitleaks:allow comment cannot silence a finding.
    config = ROOT / ".gitleaks.toml"
    command = ["gitleaks", *args, "--no-banner", "--redact", "--ignore-gitleaks-allow", "--config", str(config)]
    return [] if subprocess.run(command).returncode == 0 else ["gitleaks found a secret; its report is above"]


def resolve(revision):
    return git("rev-parse", "--verify", f"{revision}^{{commit}}").stdout.decode().strip()


def range_tip(revision_range):
    return resolve(revision_range.rsplit("..", 1)[-1] or "HEAD")


def annotated_tags(objects):
    """The annotated tag objects among `objects`, and the tags that they point to in turn."""
    tags = []
    pending = list(objects)
    while pending:
        name = pending.pop()
        if git("cat-file", "-t", name).stdout.decode().strip() == "tag" and name not in tags:
            tags.append(name)
            target = git("cat-file", "tag", name).stdout.decode().split("\n", 1)[0].removeprefix("object ")
            pending.append(target)
    return tags


def finish(findings, what):
    for finding in findings:
        print(finding)
    if findings:
        print(f"check-public: {len(findings)} findings in {what}.", file=sys.stderr)
        sys.exit(1)
    print(f"check-public: passed for {what}.")


def scan_path(file, rules):
    local = LocalData()
    local.report_skipped()
    data = Path(file).read_bytes()
    patterns = Patterns(local.literals, local.emails)
    findings = [f"{file}{'' if n is None else f':{n}'}: {label}" for n, label, _ in patterns.findings(data)]
    name = Path(file).name.lower()
    if name.endswith(KEY_TYPES) or ".keychain" in name:
        findings.append(f"{file}: a key, certificate or profile file")
    if hashlib.sha256(data).hexdigest() in rules.hashes:
        findings.append(f"{file}: a recording from scripts/recordings.json")
    if local.gitleaks:
        findings += run_gitleaks("dir", file)
    finish(findings, file)


def main():
    parser = argparse.ArgumentParser(prog="check-public.sh", description="The pre-publish scan.")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--push", nargs=2, metavar=("REMOTE", "URL"), help="the pre-push hook; refs come on stdin")
    mode.add_argument("--commits", metavar="RANGE", help="a commit range; fails closed like a push to the public repo")
    mode.add_argument("--ci", nargs="?", const="", metavar="RANGE", help="CI: the checks that need no local data")
    mode.add_argument("--path", metavar="FILE", help="one file in the working tree")
    parser.add_argument("--all", action="store_true", help="with --ci: the whole history")
    args = parser.parse_args()
    rules = Rules()
    if args.path:
        return scan_path(args.path, rules)

    if args.ci is not None:
        if bool(args.ci) == args.all:
            parser.error("--ci takes a range or --all")
        if not shutil.which("gitleaks"):
            fail("--ci needs gitleaks")
        revisions = ["--all"] if args.all else [args.ci]
        tips = [range_tip("HEAD" if args.all else args.ci)]
        refs = git("for-each-ref", "--format=%(objectname)", "refs/tags").stdout.decode().split() if args.all else []
        patterns = Patterns([], [("an email from the commit history", email) for email in history_emails()])
        commits = commit_list(revisions)
        findings = run_gitleaks("git", "--log-opts", " ".join(revisions), str(ROOT)) if commits else []
        findings += scan_commits(commits, tips, annotated_tags(refs), rules, patterns, None)
        return finish(findings, f"{len(commits)} commits")

    local = LocalData()
    if args.push:
        remote, url = args.push
        pushed = []
        for line in sys.stdin.read().splitlines():
            fields = line.split()
            if len(fields) == 4 and set(fields[1]) != {"0"}:
                pushed.append(fields[1])
        tags = annotated_tags(pushed)
        tips = sorted({resolve(name) for name in pushed})
        revisions = tips + ["--not", f"--remotes={remote}"]
        if PUBLIC_REMOTE.search(url):
            local.require(f"a push to {url}")
        else:
            local.report_skipped()
    else:
        tips = [range_tip(args.commits)]
        tags = []
        revisions = [args.commits]
        local.require("--commits")
    commits = commit_list(revisions) if tips else []
    findings = []
    if commits and local.gitleaks:
        findings += run_gitleaks("git", "--log-opts", " ".join(revisions), str(ROOT))
    findings += scan_commits(commits, tips, tags, rules, Patterns(local.literals, local.emails), local.email)
    finish(findings, f"{len(commits)} commits")


if __name__ == "__main__":
    main()
