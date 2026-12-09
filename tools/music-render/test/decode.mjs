import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

/** The audio file `name` in `folder`, decoded to 16-bit WAV, as samples from -1 to 1. */
export function decode(folder, name) {
  const dir = mkdtempSync(join(tmpdir(), "loop-test-"));
  try {
    const wav = join(dir, "clip.wav");
    execFileSync("afconvert", ["-f", "WAVE", "-d", "LEI16", join(folder, name), wav]);
    const bytes = readFileSync(wav);
    for (let at = 12; at + 8 <= bytes.length; at += 8 + bytes.readUInt32LE(at + 4)) {
      if (bytes.toString("ascii", at, at + 4) === "data") {
        const count = bytes.readUInt32LE(at + 4) / 2;
        return Float32Array.from({ length: count }, (_, i) => bytes.readInt16LE(at + 8 + 2 * i) / 32768);
      }
    }
    throw new Error("no data chunk");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

/** The largest fourth difference x[m-2] - 4x[m-1] + 6x[m] - 4x[m+1] + x[m+2] over the four centres that straddle the
 * seam of a loop (`stepAt` in render.mjs). A tone's own curvature stays under it; a click does not. */
export function seamStep(x) {
  const n = x.length;
  const v = Array.from({ length: 8 }, (_, i) => x[(n - 4 + i) % n]);
  let step = 0;
  for (let m = 2; m < 6; m++) step = Math.max(step, Math.abs(v[m - 2] - 4 * v[m - 1] + 6 * v[m] - 4 * v[m + 1] + v[m + 2]));
  return step;
}

export const seamLimit = 10 ** (-50.5 / 20);

/** The RMS level in dB of the whole of `x` and of the 25 ms on each side of its seam, as [loop, seam]. */
export function seamLevels(x) {
  const rms = (y) => 10 * Math.log10(y.reduce((sum, v) => sum + v * v, 0) / y.length + 1e-20);
  const window = Math.round(0.025 * 44100);
  return [rms(x), rms([...x.subarray(x.length - window), ...x.subarray(0, window)])];
}
