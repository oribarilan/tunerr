#!/usr/bin/env python3
"""Write CREDITS and Resources/credits.json from the bundled clips and each scene's raw/meta.json.

Usage: python3 -I scripts/credits.py   (from the repository root, or from anywhere)

Each file in Resources/Audio/<scene>/ of a recorded scene is credited to the Freesound recording whose id starts its
name (714265.mp3 and 811988_3.mp3 come from recordings 714265 and 811988). The music scenes and Noise have no
recordings, so the script skips them by the kind in their Scene file. The source lists are in
prototypes/scenes/<scene>/raw/meta.json of the main checkout, which links them from the private checkout (see
scripts/link-private.sh). raw/meta.json does not keep the CC BY version, so scripts/license-versions.json gives it for
each CC-BY recording, as its Freesound page shows. The script writes nothing unless fetch-recordings.py --check passes,
so the credits always describe the pinned recordings. It stops with an error when a bundled file has no entry in its
source list, or a CC-BY recording has no version.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from recorded_scenes import recorded_scenes  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
# The recorded scenes in the order of the Version 1 scenes requirement in the scene-library spec.
SCENES = ["forest", "rain", "tent", "night", "campfire", "ocean", "cafe", "library", "train"]
CC0 = ("CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/")
# The deed URLs as Freesound links them.
CC_BY_URLS = {
    "3.0": "http://creativecommons.org/licenses/by/3.0/",
    "4.0": "https://creativecommons.org/licenses/by/4.0/",
}
HEADER = (
    "Tunerr plays these recordings from Freesound (https://freesound.org). Each entry gives the recording, its\n"
    "author, its license and the bundled files that were cut from it.\n"
)


def fail(message):
    sys.exit(f"credits.py: {message}")


def clip_key(name):
    """Sorts 811988_2.mp3 before 811988_10.mp3."""
    match = re.fullmatch(r"(\d+)(?:_(\d+))?\.mp3", name)
    if not match:
        fail(f"cannot tell the recording of bundled file {name}")
    return match.group(1), int(match.group(2) or -1)


def license_of(recording, scene, versions):
    """The license name and deed URL of a recording."""
    if recording["license"] == "CC0":
        return CC0
    if recording["license"] != "CC-BY":
        fail(f"recording {recording['id']} of {scene} has license {recording['license']}, not CC0 or CC-BY")
    version = versions.get(recording["id"])
    if version not in CC_BY_URLS:
        fail(f"CC-BY recording {recording['id']} of {scene} has no known version in scripts/license-versions.json")
    return f"CC BY {version}", CC_BY_URLS[version]


def main_checkout():
    """The main checkout, which git worktree list names first. Only it has the links to the private checkout."""
    result = subprocess.run(["git", "-C", str(REPO), "worktree", "list", "--porcelain"], capture_output=True, text=True)
    if result.returncode != 0:
        fail(f"{REPO} is not a git checkout, so the main checkout with the source lists is unknown")
    return Path(result.stdout.splitlines()[0].removeprefix("worktree "))


def check_recordings():
    result = subprocess.run(
        [sys.executable, "-I", str(REPO / "scripts" / "fetch-recordings.py"), "--check"], capture_output=True, text=True)
    if result.returncode != 0:
        sys.stderr.write(result.stdout + result.stderr)
        fail("fetch-recordings.py --check failed, so nothing was written. Fetch the recordings first.")


def scene_credits(scene, versions, prototypes):
    audio = REPO / "Resources" / "Audio" / scene
    meta_name = f"prototypes/scenes/{scene}/raw/meta.json"
    meta_path = prototypes / "scenes" / scene / "raw" / "meta.json"
    if not meta_path.is_file():
        fail(f"{meta_name} is missing in the main checkout. Run scripts/link-private.sh to link the private checkout.")
    meta = json.loads(meta_path.read_text())
    by_id = {recording["id"]: recording for recording in meta}
    files = sorted((path.name for path in audio.glob("*.mp3")), key=clip_key)
    for name in files:
        if clip_key(name)[0] not in by_id:
            fail(f"bundled file Audio/{scene}/{name} has no source entry in {meta_name}")
    credits = []
    for recording in meta:
        bundled = [f"Audio/{scene}/{name}" for name in files if clip_key(name)[0] == recording["id"]]
        if not bundled:
            continue
        license_name, license_url = license_of(recording, scene, versions)
        credits.append({
            "scene": scene,
            "title": recording["title"],
            "author": recording["user"],
            "license": license_name,
            "licenseURL": license_url,
            "url": recording["url"],
            "files": bundled,
        })
    return credits


def scene_file(scene):
    return json.loads((REPO / "Resources" / "Scenes" / f"{scene}.json").read_text())


def main():
    check_recordings()
    folders = {path.name for path in (REPO / "Resources" / "Audio").iterdir() if path.is_dir()}
    if strays := sorted(folder for folder in folders if not (REPO / "Resources" / "Scenes" / f"{folder}.json").is_file()):
        fail(f"Resources/Audio/{strays[0]} has no Scene file Resources/Scenes/{strays[0]}.json")
    recorded = folders & set(recorded_scenes(REPO))
    if unknown := sorted(recorded - set(SCENES)):
        fail(f"Resources/Audio/{unknown[0]} is not in SCENES; add it in the order of the scene-library spec")
    versions = json.loads((REPO / "scripts" / "license-versions.json").read_text())
    prototypes = main_checkout() / "prototypes"
    sections = []
    all_credits = []
    for scene in [scene for scene in SCENES if scene in recorded]:
        title = scene_file(scene)["title"]
        credits = scene_credits(scene, versions, prototypes)
        all_credits += credits
        entries = [
            f"Recording: {c['title']}\nURL: {c['url']}\nAuthor: {c['author']}\n"
            f"License: {c['license']}, {c['licenseURL']}\nFiles: {', '.join(c['files'])}\n"
            for c in credits
        ]
        sections.append(f"{title}\n\n" + "\n".join(entries))
    (REPO / "CREDITS").write_text(HEADER + "\n" + "\n".join(sections))
    (REPO / "Resources" / "credits.json").write_text(json.dumps(all_credits, indent=1, ensure_ascii=False) + "\n")
    print(f"Wrote CREDITS and Resources/credits.json: {len(all_credits)} recordings in {len(sections)} scenes.")


if __name__ == "__main__":
    main()
