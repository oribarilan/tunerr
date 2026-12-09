// Renders a music prototype's voices to the app's audio files with the prototype's own code.
// Usage: node render.mjs <scene> [--prototypes <folder>] [--out <folder>]
// See README.md.
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync, mkdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { chromium } from "playwright-core";

const sampleRate = 44100;
// The first sample above -60 dBFS starts the note file.
const onsetLevel = 10 ** (-60 / 20);
// The note file ends after its last sample above -80 dBFS.
const tailLevel = 10 ** (-80 / 20);
const maxStartFrames = Math.round(0.001 * sampleRate);
const seamFrames = Math.round(0.01 * sampleRate);
const defaultMaxFolderBytes = 8 * 1024 * 1024;
// The decoded clips of a scene: 32-bit float samples, as the app holds them. An adapter can set `maxDecodedBytes`.
const defaultMaxDecodedBytes = 64 * 1024 * 1024;
// A loop renders this long past its end. The fold blends it into the start.
const foldSeconds = 3;
// A loop's seam: the RMS level of the 25 ms on each side must stay within 1 dB of the loop's mean, and the fourth
// difference across the seam must stay under -50.5 dBFS (see `stepAt`). A voice repeats after the loop when its tail
// differs from its start by at most -60 dBFS.
const seamWindow = Math.round(0.025 * sampleRate);
const seamLevelDb = 1;
const seamStep = 10 ** (-50.5 / 20);
const repeatLimit = 10 ** (-60 / 20);
// The seam search keeps the passing seam with the lowest step among the first `seamPasses` that pass.
const seamPasses = 3;
// Where a seam may fall: the 50 ms level across it within 0.25 dB (in log10 of the power ratio) of the mean. The tool
// tries up to `seamChoices` places, at least 5 ms apart.
const seamLevelError = 0.025;
const seamChoices = 40;
const seamSpacing = Math.round(0.005 * sampleRate);
// Beds and loops: AAC at 160 kbps in M4A.
const aacFormat = ["-f", "m4af", "-d", "aac", "-b", "160000"];

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const option = (name, fallback) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : fallback;
};
const scene = args[0];
if (!scene || !/^[a-z]+$/.test(scene)) {
  console.error("Usage: node render.mjs <scene> [--prototypes <folder>] [--out <folder>]");
  process.exit(2);
}
// The prototypes folder of the main checkout, which `git worktree list` names first, so a worktree finds it too.
const mainPrototypes = () => {
  try {
    const list = execFileSync("git", ["worktree", "list", "--porcelain"], { cwd: here, encoding: "utf8" });
    return join(list.split("\n")[0].replace(/^worktree /, ""), "prototypes");
  } catch {
    return join(here, "../../prototypes");
  }
};
const prototypes = resolve(option("--prototypes") ?? mainPrototypes());
const out = resolve(option("--out", join(here, "../../Resources/Audio", scene)));
const adapter = await import(pathToFileURL(join(here, "adapters", `${scene}.mjs`)).href);
const maxFolderBytes = adapter.maxFolderBytes ?? defaultMaxFolderBytes;
const maxDecodedBytes = adapter.maxDecodedBytes ?? defaultMaxDecodedBytes;

const work = mkdtempSync(join(tmpdir(), "music-render-"));
mkdirSync(out, { recursive: true });
for (const file of readdirSync(out)) {
  if (/\.(caf|m4a)$/.test(file) || file === "manifest.json") rmSync(join(out, file));
}

const browser = await chromium.launch({ channel: "chrome", headless: true });
const manifest = {};
const loopFrames = {};
const keepStart = new Set();
try {
  const page = await browser.newPage();
  // The prototype loads web fonts; the render needs no network.
  await page.route("**/*", (route) => (route.request().url().startsWith("file:") ? route.continue() : route.abort()));
  // A seeded Math.random, so that a render gives the same files each time. The prototype reads it at load.
  // An adapter sets the global `fixedRandom` to take a voice's random spread out of one call.
  await page.addInitScript(() => {
    let seed = 1;
    Math.random = () => {
      if (globalThis.fixedRandom !== undefined) return globalThis.fixedRandom;
      seed = (seed + 0x6d2b79f5) | 0;
      let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  });
  const errors = [];
  // An adapter reports what it changed with a console line that starts with "snap ".
  page.on("console", (message) => message.text().startsWith("snap ") && console.log(message.text()));
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto(pathToFileURL(join(prototypes, adapter.page)).href);
  if (errors.length) throw new Error(`The prototype failed to load: ${errors.join("; ")}`);

  const render = async (sound, seconds) => {
    const { play, ...spec } = sound;
    const base64 = await page.evaluate(
      async ({ setupSource, playSource, spec, frames, sampleRate }) => {
        const offline = new OfflineAudioContext(1, frames, sampleRate);
        (0, eval)(`(${setupSource})`)(offline);
        const probe = offline.createGain();
        probe.connect(offline.destination);
        await (0, eval)(`(${playSource})`)({ in: probe, delayIn: offline.createGain() }, spec);
        const bytes = new Uint8Array((await offline.startRendering()).getChannelData(0).buffer);
        let text = "";
        for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
        return btoa(text);
      },
      {
        setupSource: adapter.setup.toString(), playSource: play.toString(), spec,
        frames: Math.ceil(seconds * sampleRate), sampleRate,
      },
    );
    const bytes = Buffer.from(base64, "base64");
    return new Float32Array(bytes.buffer, bytes.byteOffset, bytes.byteLength / 4);
  };

  for (const note of adapter.notes) {
    const raw = await render(note, note.seconds);
    const scaled = raw.map((x) => x / note.velocity);
    const onset = scaled.findIndex((x) => Math.abs(x) > onsetLevel);
    if (onset < 0) throw new Error(`${note.source} is silent`);
    // A note with `keepStart` keeps its first frames: a riser fades in from silence and the composer needs its length.
    const start = note.keepStart ? 0 : onset;
    let end = scaled.length;
    while (end > start && Math.abs(scaled[end - 1]) < tailLevel) end--;
    const samples = scaled.subarray(start, end);
    const file = `${note.source}.caf`;
    encode(samples, file, ["-f", "caff", "-d", "alac"]);
    if (note.keepStart) keepStart.add(note.source);
    manifest[note.source] = {
      kind: "notes", files: [file], layer: note.layer, voice: note.voice,
      ...(note.midi === undefined ? {} : { midi: note.midi }), velocity: note.velocity,
      levelDb: round(loudestDb(samples, Math.round(0.125 * sampleRate))),
    };
  }
  for (const bed of adapter.beds ?? []) {
    const raw = await render(bed, bed.warmup + bed.loop);
    const from = bed.warmup * sampleRate;
    const samples = raw.subarray(from, from + bed.loop * sampleRate);
    const file = `${bed.source}.m4a`;
    encode(samples, file, aacFormat);
    manifest[bed.source] = { kind: "bed", files: [file], layer: bed.layer, levelDb: round(rmsDb(samples)) };
  }
  for (const held of adapter.loops ?? []) {
    const warmup = (held.warmup ?? 0) * sampleRate;
    const raw = (await render(held, (held.warmup ?? 0) + held.loop + foldSeconds)).subarray(warmup);
    const { loop, seams } = seamlessLoop(raw, held.loop * sampleRate);
    // The encoder adds its own noise at the file's edges, so each seam is encoded, decoded and checked. The file
    // keeps the lowest decoded step among the first `seamPasses` seams that pass, for margin on a re-render. When
    // none passes, the last try stays and the final check reports it.
    const file = `${held.source}.m4a`;
    let samples;
    let best;
    let tried = 0;
    let passed = 0;
    for (const at of seams) {
      samples = Float32Array.from({ length: loop.length }, (_, i) => loop[(i + at) % loop.length]);
      encode(samples, file, aacFormat);
      tried++;
      const result = loopSeamCheck(decode(join(out, file), `${held.source}.try.wav`));
      if (result.ok && (!best || result.step < best.step)) {
        best = { step: result.step, samples, bytes: readFileSync(join(out, file)) };
      }
      if (result.ok && ++passed === seamPasses) break;
    }
    if (best) {
      samples = best.samples;
      writeFileSync(join(out, file), best.bytes);
    }
    console.log(`${held.source}: seam search tried ${tried}, ${passed} passed`);
    loopFrames[held.source] = samples.length;
    manifest[held.source] = {
      kind: "notes", files: [file], layer: held.layer, voice: held.voice,
      ...(held.midi === undefined ? {} : { midi: held.midi }), velocity: held.velocity, loop: true,
      levelDb: round(rmsDb(samples)),
    };
  }
} finally {
  await browser.close();
}
writeFileSync(join(out, "manifest.json"), `${JSON.stringify(manifest, null, 1)}\n`);

const { failures, decodedBytes } = check();
const bytes = readdirSync(out).reduce((sum, file) => sum + statSync(join(out, file)).size, 0);
console.log(
  `\n${scene}: ${Object.keys(manifest).length} sources, ${readdirSync(out).length} files, ${
    (bytes / 1024 / 1024).toFixed(2)} MB on disk in ${out}, ${(decodedBytes / 1024 / 1024).toFixed(1)} MB decoded`,
);
if (bytes > maxFolderBytes) failures.push(`the folder is over ${maxFolderBytes / 1024 / 1024} MB`);
if (decodedBytes > maxDecodedBytes) failures.push(`the decoded clips are over ${maxDecodedBytes / 1024 / 1024} MB`);

// The levelDb map of each layer, ready to paste into the scene file.
const layers = {};
for (const [source, entry] of Object.entries(manifest)) (layers[entry.layer] ??= {})[source] = entry.levelDb;
console.log("\nlevelDb per layer:");
for (const [layer, levels] of Object.entries(layers)) console.log(`${layer}: ${JSON.stringify({ levelDb: levels })}`);
rmSync(work, { recursive: true, force: true });
if (failures.length) {
  console.error(`\nFailed checks:\n${failures.join("\n")}`);
  process.exit(1);
}
console.log("\nAll checks passed.");

/** Writes `samples` as 16-bit WAV and converts it into the output folder with afconvert's `format` arguments. */
function encode(samples, file, format) {
  const wav = join(work, `${file}.wav`);
  writeFileSync(wav, wavBytes(samples));
  execFileSync("afconvert", [...format, wav, join(out, file)]);
}

/** The first channel of the audio file at `path`, decoded to 16-bit samples from -1 to 1. */
function decode(path, name) {
  const wav = join(work, name);
  execFileSync("afconvert", ["-f", "WAVE", "-d", "LEI16", path, wav]);
  return readWav(readFileSync(wav));
}

/** Decodes every file of the manifest and checks it: afinfo reads it, a note starts within 1 ms, a bed is at
 * least 30 s long and has no step at its seam, and a loop is its length and keeps its level and its waveform across
 * its seam. The checks read the decoded file, so they see the encoder's priming and edge artifacts. Returns the
 * failures and the decoded size of all clips. */
function check() {
  const failures = [];
  let decodedBytes = 0;
  console.log("\nsource                 frames  start  peak dBFS  levelDb  seam");
  for (const [source, entry] of Object.entries(manifest)) {
    const path = join(out, entry.files[0]);
    execFileSync("afinfo", [path]);
    const x = decode(path, `${source}.decoded.wav`);
    const start = x.findIndex((v) => Math.abs(v) > onsetLevel);
    const peak = x.reduce((m, v) => Math.max(m, Math.abs(v)), 0);
    decodedBytes += x.length * 4;
    let seam = "";
    if (entry.kind === "notes" && !entry.loop && !keepStart.has(source) && !(start >= 0 && start <= maxStartFrames)) {
      failures.push(`${source}: first sample above -60 dBFS at frame ${start}`);
    }
    if (entry.kind === "bed") {
      const result = seamCheck(x);
      seam = result.text;
      if (x.length < 30 * sampleRate) failures.push(`${source}: ${x.length} frames, under 30 s`);
      if (!result.ok) failures.push(`${source}: a step at the seam (${result.text})`);
    }
    if (entry.loop) {
      const result = loopSeamCheck(x);
      seam = result.text;
      if (x.length !== loopFrames[source]) {
        failures.push(`${source}: ${x.length} frames, not ${loopFrames[source]}`);
      }
      if (!result.ok) failures.push(`${source}: the seam is not steady (${result.text})`);
    }
    if (peak >= 1) failures.push(`${source}: clips`);
    console.log(
      `${source.padEnd(20)} ${String(x.length).padStart(8)} ${String(start).padStart(6)} ${
        round(20 * Math.log10(peak)).toString().padStart(10)} ${String(entry.levelDb).padStart(8)}  ${seam}`,
    );
  }
  return { failures, decodedBytes };
}

/** Turns a render of the loop and `foldSeconds` more into a loop of `frames` that repeats without a click and
 * without a swell or dip, and lists the places where its seam may fall. The loop's start is the render's
 * continuation: over the first `foldSeconds` the loop moves from the continuing tail to the render itself with
 * weights that add to 1 (an equal-gain fold, which holds the level of a partial when the tail and the start have
 * the same phase, as they do in a tonal loop that repeats after `frames`; an equal-power fold would swell it by
 * 3 dB). A voice that does not repeat that way throws: the tail and the start must differ by at most -60 dBFS.
 *
 * A seam may fall where the 50 ms level across it is within 0.25 dB of the loop's mean (a beating pair has no
 * steady level elsewhere). The list holds those places, the ones with the smallest step first,
 * at least 5 ms apart, at most `seamChoices`: the smallest step keeps the loop's own curvature and the encoder's
 * edge artifacts down, and the caller takes the first one whose decoded file passes the seam check. */
function seamlessLoop(raw, frames) {
  const loop = raw.slice(0, frames);
  const fold = raw.length - frames;
  let residual = 0;
  for (let i = 0; i < fold; i++) residual = Math.max(residual, Math.abs(raw[frames + i] - raw[i]));
  if (residual > repeatLimit) {
    throw new Error(`voice does not repeat after ${frames / sampleRate} s: the tail differs from the start by ${
      round(20 * Math.log10(residual))} dBFS`);
  }
  for (let i = 0; i < fold; i++) loop[i] += (1 - i / fold) * (raw[frames + i] - loop[i]);
  const power = new Float64Array(3 * frames + 1);
  for (let i = 0; i < 3 * frames; i++) power[i + 1] = power[i] + loop[i % frames] ** 2;
  const mean = power[frames] / frames;
  const places = [];
  for (let at = 0; at < frames; at++) {
    const from = frames + at - seamWindow;
    const error = Math.abs(Math.log10((power[from + 2 * seamWindow] - power[from]) / (2 * seamWindow) / mean));
    if (error <= seamLevelError) places.push({ at, step: stepAt(loop, at) });
  }
  if (!places.length) throw new Error("no seam keeps the loop's level within 0.25 dB");
  const seams = [];
  for (const { at } of places.sort((a, b) => a.step - b.step)) {
    if (seams.length < seamChoices && seams.every((other) => Math.abs(other - at) > seamSpacing)) seams.push(at);
  }
  return { loop, seams };
}

/** The step at a seam that falls before sample `at` of the loop `x`: the largest fourth difference
 * x[m-2] - 4x[m-1] + 6x[m] - 4x[m+1] + x[m+2] over the four centres m that straddle the seam. A jump J reads J in
 * a second difference and at most 3J in a fourth, so the limit of -50.5 dBFS flags the same jumps as -60 dBFS
 * does in a second difference. A clean tone below about 4 kHz passes at any phase: its second difference grows with
 * pitch squared and measures the tone's own curvature, which is not a click. A steep edge or an encoder artifact on
 * either side raises the fourth difference too. */
function stepAt(x, at) {
  const n = x.length;
  const v = Array.from({ length: 8 }, (_, i) => x[(at + n - 4 + i) % n]);
  let step = 0;
  for (let m = 2; m < 6; m++) {
    step = Math.max(step, Math.abs(v[m - 2] - 4 * v[m - 1] + 6 * v[m] - 4 * v[m + 1] + v[m + 2]));
  }
  return step;
}

/** Compares the decoded loop's seam with its mean: the 25 ms on each side of the seam must have the loop's RMS
 * level within 1 dB, and the step across the seam (`stepAt`) must stay under -50.5 dBFS. */
function loopSeamCheck(x) {
  const n = x.length;
  const across = Float32Array.from([...x.subarray(n - seamWindow), ...x.subarray(0, seamWindow)]);
  const levelDiff = rmsDb(across) - rmsDb(x);
  const step = stepAt(x, 0);
  return {
    step, ok: Math.abs(levelDiff) <= seamLevelDb && step <= seamStep,
    text: `step ${round(20 * Math.log10(step + 1e-20))} dBFS, level ${round(levelDiff)} dB`,
  };
}

/** Compares the last and the first 10 ms of a loop: the step across the seam must be no larger than the largest
 * step inside those 20 ms. The level difference is only reported: 10 ms of a low rumble varies by a few dB. */
function seamCheck(x) {
  const tail = x.subarray(x.length - seamFrames);
  const head = x.subarray(0, seamFrames);
  let largest = 0;
  for (const part of [tail, head]) {
    for (let i = 1; i < part.length; i++) largest = Math.max(largest, Math.abs(part[i] - part[i - 1]));
  }
  const step = Math.abs(head[0] - tail[tail.length - 1]);
  const levels = rmsDb(tail) - rmsDb(head);
  return {
    ok: step <= largest,
    text: `step ${step.toExponential(2)} vs largest ${largest.toExponential(2)}, level diff ${round(levels)} dB`,
  };
}

function rmsDb(x) {
  let sum = 0;
  for (const v of x) sum += v * v;
  return 10 * Math.log10(sum / x.length + 1e-20);
}

/** The loudest RMS level of any `window` consecutive frames, in dBFS. */
function loudestDb(x, window) {
  const n = Math.min(window, x.length);
  let sum = 0;
  for (let i = 0; i < n; i++) sum += x[i] * x[i];
  let best = sum;
  for (let i = n; i < x.length; i++) {
    sum += x[i] * x[i] - x[i - n] * x[i - n];
    best = Math.max(best, sum);
  }
  return 10 * Math.log10(best / n + 1e-20);
}

function round(value) {
  return Math.round(value * 10) / 10;
}

function wavBytes(samples) {
  const data = Buffer.alloc(samples.length * 2);
  samples.forEach((v, i) => data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), i * 2));
  const header = Buffer.alloc(44);
  header.write("RIFF", 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write("WAVEfmt ", 8);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20); // PCM
  header.writeUInt16LE(1, 22); // mono
  header.writeUInt32LE(sampleRate, 24);
  header.writeUInt32LE(sampleRate * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write("data", 36);
  header.writeUInt32LE(data.length, 40);
  return Buffer.concat([header, data]);
}

/** The first channel of a 16-bit PCM WAV file, as samples from -1 to 1. */
function readWav(bytes) {
  let channels = 1;
  for (let at = 12; at + 8 <= bytes.length; ) {
    const id = bytes.toString("ascii", at, at + 4);
    const size = bytes.readUInt32LE(at + 4);
    if (id === "fmt ") channels = bytes.readUInt16LE(at + 10);
    if (id === "data") {
      const frames = Math.floor(size / 2 / channels);
      return Float32Array.from({ length: frames }, (_, i) => bytes.readInt16LE(at + 8 + i * 2 * channels) / 32768);
    }
    at += 8 + size + (size % 2);
  }
  throw new Error("no data chunk");
}
