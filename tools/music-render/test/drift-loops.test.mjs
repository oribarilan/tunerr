// Run after `node render.mjs drift`: each loop is its length (shimmer 8 s, the rest 16 s), has no step at its seam
// (fourth difference, -50.5 dBFS) and keeps its level within 1 dB across it; all 18 bells decode.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { decode, seamLevels, seamLimit, seamStep } from "./decode.mjs";

const folder = join(dirname(fileURLToPath(import.meta.url)), "../../../Resources/Audio/drift");
const manifest = JSON.parse(readFileSync(join(folder, "manifest.json"), "utf8"));
const loops = Object.entries(manifest).filter(([, entry]) => entry.loop);
const bells = Object.entries(manifest).filter(([, entry]) => !entry.loop);
const seconds = (entry) => (entry.voice === "shimmer" ? 8 : 16);

test("the manifest lists 8 pad, 4 drone, 4 fifth and 7 shimmer loops", () => {
  const count = (voice) => loops.filter(([, entry]) => entry.voice === voice).length;
  assert.deepEqual(["pad", "drone", "fifth", "shimmer"].map(count), [8, 4, 4, 7]);
  assert.equal(loops.length, 23);
});

for (const [source, entry] of loops) {
  test(`${source} lasts ${seconds(entry)} s and has no step above -50.5 dBFS and keeps its level within 1 dB at its seam`, () => {
    const x = decode(folder, entry.files[0]);
    const n = x.length;
    assert.equal(n, seconds(entry) * 44100);
    assert.ok(seamStep(x) <= seamLimit, "fourth difference across the seam");
    const [loop, seam] = seamLevels(x);
    assert.ok(Math.abs(seam - loop) <= 1, `level across the seam differs by ${seam - loop} dB`);
  });
}

test("the manifest lists 18 bells and each decodes to a sound", () => {
  assert.equal(bells.length, 18);
  for (const [source, entry] of bells) {
    const x = decode(folder, entry.files[0]);
    assert.ok(x.length > 44100 && x.some((v) => Math.abs(v) > 0.01), `${source} decodes to a bell`);
  }
});
