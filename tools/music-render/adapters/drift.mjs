// The Drift prototype's voices: what to render and how to call the prototype's own functions.
//
// Each `play(layer, spec)` runs inside the prototype page after `setup`, with the page's globals in scope.
// `layer.in` goes straight to the output, so every voice renders dry: no reverb, no distance, no pan. The pad
// filter, the layer tone, the fades and the note pan come from the app, not from these files.

export const page = "music/drift.html";

/** Drift is at most 10 MB on disk. */
export const maxFolderBytes = 10 * 1024 * 1024;

/** Drift's decoded clips are at most 68 MB: 23 loops, 18 bells. */
export const maxDecodedBytes = 68 * 1024 * 1024;

/** Runs in the page before each render. `initAudio` builds the prototype's graph on the offline context, which
 * sets the globals `ctx`, `E` and the rest. The prototype's own graph ends in `master`, whose gain stays 0, so only
 * the voice under test is heard.
 *
 * `onLoop(hz, seconds)` is the loop snap: the whole number of cycles per loop nearest to `hz`, as a frequency, at
 * most half a cycle per loop away. A voice made only of such frequencies repeats after `seconds`. `logSnap` prints
 * what a snap changed, for the render's output. `droneFilter` is the drone's low-pass. A play function runs alone
 * in the page, so a helper that two of them share lives here. */
export function setup(offline) {
  window.AudioContext = function () {
    return offline;
  };
  initAudio();
  window.onLoop = (hz, seconds) => Math.round(hz * seconds) / seconds;
  window.logSnap = (source, what, before, after, unit) =>
    console.log(`snap ${source} ${what}: ${before.toFixed(4)} -> ${after.toFixed(4)} ${unit}`);
  // The 700 Hz low-pass of `droneGroup()`, into the output.
  window.droneFilter = (layer) => {
    const lp = ctx.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.value = 700;
    lp.connect(layer.in);
    return lp;
  };
}

/** `from` to `to`, one MIDI note every 4 semitones. The renderer shifts each by at most 2 semitones, so the last
 * pitch may stop 2 below `to`. */
const every4 = (from, to) => Array.from({ length: Math.floor((to - from) / 4) + 1 }, (_, i) => from + 4 * i);

/** One pad pitch: the detuned sawtooth pair of `padGroup()` with its slow detune drift, without the filter, pan or
 * gain fade. `padGroup` builds four pitches at once, so this calls the prototype's `osc`, `mtof` and `R` for one.
 * The pair sits at ±(4 + 5R) cents and each oscillator has a detune LFO of 0.04 + 0.08R Hz, ±(3 + 4R) cents.
 *
 * A loop must repeat after `spec.loop` seconds, so each LFO rate snaps to a whole number of cycles per loop and
 * each pitch snaps to a whole number of cycles over the loop (the sum of the pitch ratios, numerically), at most
 * half a cycle, 1/32 Hz, away. Then every partial returns to its own phase at the seam.
 *
 * That is not enough for a sawtooth. Chrome adds the phase in 32-bit floats, so the phase at the seam is off by a
 * few millionths of a cycle, and the steep edge of the sawtooth turns that into a tail/start difference above -60 dBFS. The error
 * depends on how the floats round, so the play function renders the oscillator alone, measures how far its tail is
 * from its start, and tries the next float pitch (the detune takes up the difference, so the pitch stays within
 * a thousandth of a cent) until the error is under -67 dBFS. */
async function padNote(layer, spec) {
  const sr = ctx.sampleRate;
  const frames = spec.loop * sr;
  const fold = 3 * sr;
  const gain = 0.05;
  // The prototype draws each side's cents, LFO rate and depth in turn. Each rate snaps to 1 or 2 cycles per 16 s. When
  // both sides land on the same count, their drifts would run in lock step from phase 0, so the side whose wanted
  // rate is closer to the other count moves to it.
  const sides = [-1, 1].map((side) => ({
    side, wantedCents: side * (4 + 5 * R()), lfoWanted: 0.04 + 0.08 * R(), depth: 3 + 4 * R(),
  }));
  for (const one of sides) one.cycles = Math.max(1, Math.round(one.lfoWanted * spec.loop));
  if (sides[0].cycles === sides[1].cycles) {
    const other = sides[0].cycles === 1 ? 2 : 1;
    const moved = sides.reduce((a, b) =>
      Math.abs(a.lfoWanted * spec.loop - other) <= Math.abs(b.lfoWanted * spec.loop - other) ? a : b);
    console.log(`snap ${spec.source} side ${moved.side} drift LFO moved from ${moved.cycles} to ${other} cycles per loop`);
    moved.cycles = other;
  }
  for (const { side, wantedCents, lfoWanted, depth, cycles } of sides) {
    const lfoHz = cycles / spec.loop;
    // The pitch turns `hz × 2^(cents / 1200) × swing / sampleRate` times over the loop, where `swing` is the sum of
    // the LFO's pitch ratios over the loop's frames.
    let swing = 0;
    for (let k = 0; k < frames; k++) swing += Math.pow(2, (depth * Math.sin((2 * Math.PI * lfoHz * k) / sr)) / 1200);
    const wanted = mtof(spec.midi) * Math.pow(2, wantedCents / 1200);
    const turns = Math.round((wanted * swing) / sr);
    const exact = (turns * sr) / swing;
    let hz;
    let cents;
    let tries = 0;
    for (let worst = Infinity; worst > 10 ** (-67 / 20); tries++) {
      if (tries === 60) throw new Error(`${spec.source}: no float pitch gives a steady seam`);
      hz = Math.fround(exact * Math.pow(2, -wantedCents / 1200) * (1 + tries * 2 ** -23));
      cents = 1200 * Math.log2(exact / hz);
      const alone = new OfflineAudioContext(1, frames + fold, sr);
      const saw = alone.createOscillator();
      saw.type = "sawtooth";
      saw.frequency.value = hz;
      saw.detune.value = cents;
      const swingLfo = alone.createOscillator();
      const swingDepth = alone.createGain();
      swingLfo.frequency.value = lfoHz;
      swingDepth.gain.value = depth;
      swingLfo.connect(swingDepth);
      swingDepth.connect(saw.detune);
      saw.connect(alone.destination);
      saw.start(0);
      swingLfo.start(0);
      const heard = (await alone.startRendering()).getChannelData(0);
      worst = 0;
      for (let i = 0; i < fold; i++) worst = Math.max(worst, Math.abs(heard[frames + i] - heard[i]) * gain);
    }
    logSnap(spec.source, `side ${side} pitch (${wantedCents.toFixed(2)} cents), ${tries} floats tried`, wanted,
      hz * Math.pow(2, cents / 1200), "Hz");
    logSnap(spec.source, `side ${side} drift LFO`, lfoWanted, lfoHz, "Hz");
    const o = osc("sawtooth", hz, 0, layer.in, gain);
    o.detune.value = cents;
    osc("sine", lfoHz, 0, o.detune, depth);
  }
}

/** The root part of `droneGroup()`: two sines a little apart (f and f × 1.002), the triangle an octave up and the
 * saw, through the low-pass, without the breathing and without the fifth. Every frequency snaps to a whole number
 * of cycles per loop. The triangle follows the snapped root, so that it stays an octave above it. */
function droneNote(layer, spec) {
  const lp = droneFilter(layer);
  const f = onLoop(mtof(spec.midi), spec.loop);
  const apart = onLoop(mtof(spec.midi) * 1.002, spec.loop);
  logSnap(spec.source, "root", mtof(spec.midi), f, "Hz");
  logSnap(spec.source, "partner sine (the beat)", mtof(spec.midi) * 0.002, apart - f, "Hz");
  osc("sine", f, 0, lp, 0.32);
  osc("sine", apart, 0, lp, 0.22);
  osc("triangle", 2 * f, 0, lp, 0.12);
  osc("sawtooth", f, 0, lp, 0.035);
}

/** The fifth part of `droneGroup()`: the sine at 1.5 f and the sine at 3 f through the same low-pass, at a fifth
 * gain of 1 (the app sets it). The file's MIDI note is the drone root; the fifth plays above it. */
function fifthNote(layer, spec) {
  const lp = droneFilter(layer);
  const fifth = onLoop(1.5 * mtof(spec.midi), spec.loop);
  logSnap(spec.source, "fifth", 1.5 * mtof(spec.midi), fifth, "Hz");
  osc("sine", fifth, 0, lp, 0.2);
  osc("sine", 2 * fifth, 0, lp, 0.05);
}

/** One partial of `shimmerGroup()`: two sines a slow beat apart (0.3 + 1.5R Hz) through the 900 Hz high-pass, held
 * steady at the part gain of the prototype's loudest state, 0.035, which is the level the app plays. Both sines snap
 * to a whole number of cycles per loop, so the beat does too. */
function shimmerNote(layer, spec) {
  const hp = ctx.createBiquadFilter();
  hp.type = "highpass";
  hp.frequency.value = 900;
  hp.connect(layer.in);
  const part = ctx.createGain();
  part.gain.value = 0.035;
  part.connect(hp);
  const f = onLoop(mtof(spec.midi), spec.loop);
  const beat = 0.3 + 1.5 * R();
  const apart = onLoop(mtof(spec.midi) + beat, spec.loop);
  logSnap(spec.source, "pitch", mtof(spec.midi), f, "Hz");
  logSnap(spec.source, "beat", beat, apart - f, "Hz");
  osc("sine", f, 0, part, 0.5);
  osc("sine", apart, 0, part, 0.5);
}

/** The cycle length of a bell, `bell()` with the random length fixed at the middle of 3.5 to 6 s. */
const bellSeconds = (midi) => 4.75 * (1 - 0.25 * Math.min(1, Math.max(0, (midi - 78) / 20)));

/** One FM bell, played by `bell()` with Distance 0. The voice calls `E.bells` for its two output chains and picks
 * its length with `rnd`, so the play function points the dry chain at the output, drops the wet chain, fixes the
 * random number at 0.5, which makes the length 4.75 s before the high-pitch factor, and swaps the stereo panner for
 * a plain gain, so that the file is mono at unity. */
function bellNote(layer, spec) {
  const e = E.bells;
  e.dry = { vol: layer.in };
  e.wet = { vol: ctx.createGain() };
  ctx.createStereoPanner = () => Object.assign(ctx.createGain(), { pan: { value: 0 } });
  fixedRandom = 0.5;
  bell(0, spec.midi, spec.velocity, 0, 0);
  fixedRandom = undefined;
  delete ctx.createStereoPanner;
}

/** Bells: MIDI 69 to 103, at the two velocities the composer plays. A bell rings for `bellSeconds` and stops 0.1 s
 * after that. */
export const notes = every4(69, 103).flatMap((midi) =>
  [0.55, 0.8].map((velocity) => ({
    source: `bell-${midi}-v${Math.round(velocity * 100)}`,
    layer: "bells", voice: "bell", midi, velocity, seconds: bellSeconds(midi) + 0.1, play: bellNote,
  })),
);

/** Held-note loops. Filters start from rest, so each filtered loop renders `warmup` seconds first and the tool
 * drops them: the loop is periodic, so any 16 s (or 8 s) of it repeats. */
export const loops = [
  ...every4(45, 75).map((midi) => ({ source: `pad-${midi}`, layer: "pad", voice: "pad", loop: 16, play: padNote, midi })),
  ...every4(33, 45).map((midi) => ({
    source: `drone-${midi}`, layer: "drone", voice: "drone", loop: 16, warmup: 1, play: droneNote, midi,
  })),
  ...every4(33, 45).map((midi) => ({
    source: `fifth-${midi}`, layer: "drone", voice: "fifth", loop: 16, warmup: 1, play: fifthNote, midi,
  })),
  ...every4(81, 105).map((midi) => ({
    source: `shimmer-${midi}`, layer: "shimmer", voice: "shimmer", loop: 8, warmup: 1, play: shimmerNote, midi,
  })),
].map((held) => ({ velocity: 1, ...held }));
