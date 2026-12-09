// Run after `node render.mjs techno`: each riser clip keeps its whole length, 32 steps at its tempo plus 0.02 s.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const folder = join(dirname(fileURLToPath(import.meta.url)), "../../../Resources/Audio/techno");
const sampleRate = 44100;

/** The number of frames in a CAF file, read by converting it to WAV. */
function frames(file) {
  const dir = mkdtempSync(join(tmpdir(), "riser-test-"));
  try {
    const wav = join(dir, "clip.wav");
    execFileSync("afconvert", ["-f", "WAVE", "-d", "LEI16", join(folder, file), wav]);
    const bytes = readFileSync(wav);
    for (let at = 12; at + 8 <= bytes.length; at += 8 + bytes.readUInt32LE(at + 4)) {
      if (bytes.toString("ascii", at, at + 4) === "data") return bytes.readUInt32LE(at + 4) / 2;
    }
    throw new Error("no data chunk");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

for (const tempo of [112, 126, 142]) {
  test(`riser-${tempo} lasts 32 steps at ${tempo} BPM plus 0.02 s`, () => {
    const seconds = (32 * 60) / (4 * tempo) + 0.02;
    assert.equal(frames(`riser-${tempo}.caf`), Math.ceil(seconds * sampleRate));
  });
}
