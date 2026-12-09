"""The one definition of a recorded scene for the scripts: a Scene file in Resources/Scenes whose kind is not music or
noise. Its audio is other people's recordings, which live in the private repo. The Swift side has the same rule in
SceneKind.isRecorded. A new kind counts as recorded until it is added to UNRECORDED_KINDS, so a mistake keeps audio
private.
"""

import json
from pathlib import Path

# The kinds whose audio is ours: the music is rendered by tools/music-render, and Noise is made on the device.
UNRECORDED_KINDS = frozenset({"music", "noise"})


def recorded_scenes(repo):
    """The ids of the recorded scenes in the repo at `repo`, sorted."""
    files = sorted((Path(repo) / "Resources" / "Scenes").glob("*.json"))
    return [file.stem for file in files if json.loads(file.read_text()).get("kind") not in UNRECORDED_KINDS]
