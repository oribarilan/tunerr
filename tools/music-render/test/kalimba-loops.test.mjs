// Run after `node render.mjs kalimba`: each pad loop is 16 s long and has no step at its seam (fourth difference,
// -50.5 dBFS).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { decode, seamLimit, seamStep } from "./decode.mjs";

const folder = join(dirname(fileURLToPath(import.meta.url)), "../../../Resources/Audio/kalimba");
const manifest = JSON.parse(readFileSync(join(folder, "manifest.json"), "utf8"));
const loops = Object.entries(manifest).filter(([, entry]) => entry.loop);

test("the manifest lists the 12 pad loops", () => {
  assert.equal(loops.length, 12);
});

for (const [source, entry] of loops) {
  test(`${source} lasts 16 s and has no step above -50.5 dBFS at its seam`, () => {
    const x = decode(folder, entry.files[0]);
    const n = x.length;
    assert.equal(n, 16 * 44100);
    assert.ok(seamStep(x) <= seamLimit, "fourth difference across the seam");
  });
}
