// The Kalimba prototype's voices: what to render and how to call the prototype's own functions.
//
// Each `play(layer, spec)` runs inside the prototype page after `setup`, with the page's globals in scope.
// `layer.in` goes straight to the output, so every voice renders dry: no reverb, no distance, no pan. The pad
// filter, its gain envelope and the note pan come from the app, not from these files.

export const page = "music/kalimba.html";

/** Kalimba is at most 8 MB on disk. */
export const maxFolderBytes = 8 * 1024 * 1024;

/** Runs in the page before each render. `initAudio` builds the prototype's graph on the offline context, which
 * sets the globals `ctx` and `noise`. The prototype's own graph ends in `master`, whose gain stays 0, so only
 * the voice under test is heard. */
export function setup(offline) {
  window.AudioContext = function () {
    return offline;
  };
  initAudio();
}

/** `from` to `to`, one MIDI note every 4 semitones. The renderer shifts each by at most 2 semitones. */
const every4 = (from, to) => Array.from({ length: (to - from) / 4 + 1 }, (_, i) => from + 4 * i);

// Tines run from MIDI 31 to 103, at the velocities of a phrase's first note (0.85) and its later notes (0.6 to 0.8).
// The FM pluck grows with velocity, so there is a soft and a hard copy.
const tinePitches = every4(31, 103);
const tineVelocities = [0.6, 0.85];

/** One kalimba tine, played by `tine()` with Distance 0 and at the nominal length. The answer and the low tines
 * play these files too. The voice calls `E[id]` for its two output chains and picks its length with `rnd`, so the
 * play function points the dry chain at the output, drops the wet chain, fixes the random number at 0.5, which
 * makes `rnd([0.85, 1.15])` 1, and swaps the stereo panner for a plain gain, so that the file is mono at unity. */
function tineNote(layer, spec) {
  const e = E.kalimba;
  e.dry = { vol: layer.in };
  e.wet = { vol: ctx.createGain() };
  ctx.createStereoPanner = () => Object.assign(ctx.createGain(), { pan: { value: 0 } });
  fixedRandom = 0.5;
  tine({ id: "kalimba", t: 0, midi: spec.midi, vel: spec.velocity, d: 0, pan: 0 });
  fixedRandom = undefined;
  delete ctx.createStereoPanner;
}

/** One pad note: the detuned pair of `padGroup()` on one pitch, without its filter, pan or gain fade. `padGroup`
 * builds four pitches at once, so this calls the prototype's `osc`, `mtof` and `R` for one. The pair sits at
 * ±(3 + 4R) cents and each oscillator has a slow detune LFO. A loop must repeat after `spec.loop` seconds, so the
 * LFO rate snaps to a whole number of cycles per loop and the pitch snaps to a whole number of cycles over the
 * loop, at most half a cycle, 0.03 Hz, away. Then every partial returns to its own phase at the seam and the
 * pair beats the same way in each pass. */
function padNote(layer, spec) {
  const frames = spec.loop * ctx.sampleRate;
  for (const side of [-1, 1]) {
    const cents = side * (3 + 4 * R());
    const lfoHz = Math.max(1, Math.round((0.05 + 0.1 * R()) * spec.loop)) / spec.loop;
    const depth = 3 + 3 * R();
    let cycles = 0;
    for (let k = 0; k < frames; k++) {
      cycles += Math.pow(2, (cents + depth * Math.sin((2 * Math.PI * lfoHz * k) / ctx.sampleRate)) / 1200);
    }
    // `cycles` is the sum of the pitch ratios, so a pitch of `hz` turns `hz × cycles / sampleRate` times.
    const hz = (Math.round((mtof(spec.midi) * cycles) / ctx.sampleRate) * ctx.sampleRate) / cycles;
    const o = osc(spec.wave, hz, 0, layer.in, 0.08);
    o.detune.value = cents;
    osc("sine", lfoHz, 0, o.detune, depth);
  }
}

/** Short notes: the tines. */
export const notes = tinePitches.flatMap((midi) =>
  tineVelocities.map((velocity) => ({
    source: `tine-${midi}-v${Math.round(velocity * 100)}`,
    layer: "kalimba", voice: "tine", midi, velocity,
    // The tine rings for `lerp(2.6, 0.9, (midi - 43) / 50)` s and stops 0.1 s after that.
    seconds: 2.6 - 1.7 * Math.min(1, Math.max(0, (midi - 43) / 50)) + 0.3,
    play: tineNote,
  })),
);

/** Held-note loops of 16 s: pad sine notes from MIDI 31 to 43 and pad triangle notes from 43 to 71. */
export const loops = [
  ...every4(31, 43).map((midi) => ({ voice: "pad-sine", wave: "sine", midi })),
  ...every4(43, 71).map((midi) => ({ voice: "pad-tri", wave: "triangle", midi })),
].map((pad) => ({
  source: `${pad.voice}-${pad.midi}`, layer: "pad", velocity: 1, loop: 16, play: padNote, ...pad,
}));
