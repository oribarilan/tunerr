// The Lofi prototype's voices: what to render and how to call the prototype's own functions.
//
// Each `play(layer, spec)` runs inside the prototype page after `setup`, with the page's globals in scope.
// `layer.in` goes straight to the output and `layer.delayIn` goes nowhere, so every voice renders dry.
// Velocities and lengths come from the prototype's sequencer (`genStep`, `scheduleStep`, `melodyBar`).

export const page = "music/lofi.html";

/** Runs in the page before each render. `initAudio` builds the prototype's graph on the offline context, which
 * sets the globals `ctx` and `noise`. The prototype's own graph ends in `master`, whose gain stays 0, so only
 * the voice under test is heard. */
export function setup(offline) {
  window.AudioContext = function () {
    return offline;
  };
  initAudio();
}

// The slowest tempo is 70 BPM, so a step lasts 60 / 70 / 4 s.
const step = 60 / 70 / 4;
// Keys hold until the next hit, at most a bar: (nextHit - s) × step + 0.05. They stop 1 s after the hold.
const keysHold = 16 * step + 0.05;
// Bass holds at most 6 steps × 0.9 and stops 0.4 s after the hold.
const bassHold = 6 * step * 0.9;
// A melody note lasts at most 12 steps × 0.9 and stops 1.2 s after the hold.
const melodyHold = 12 * step * 0.9;

/** `from` to `to`, one MIDI note every 4 semitones. The renderer shifts each by at most 2 semitones. */
const every4 = (from, to) => Array.from({ length: (to - from) / 4 + 1 }, (_, i) => from + 4 * i);

// `voice()` keeps chord tones from 50 to 77.
const keysPitches = every4(52, 76);
// `bassRoot` gives 33 to 44; offsets reach +12 (56) and approach notes reach 31.
const bassPitches = every4(33, 57);
// The melody's `SCALE` runs from 64 to 86.
const melodyPitches = every4(64, 84);
// The FM index of `epNote` grows with velocity, so keys get a soft and a hard copy. Keys velocities run from about
// 0.35 to 1.
const keysVelocities = [0.5, 0.85];

const one = (layer, voice, velocity, seconds, play) => ({ source: voice, layer, voice, velocity, seconds, play });

/** Short notes. `velocity` is the `v` the voice is called with; the file is then divided by it, so the composer
 * passes the prototype's `v` as the note's level. */
export const notes = [
  one("drums", "kick", 1, 0.6, (l, n) => voiceKick(l, 0, n.velocity)),
  one("drums", "snare", 1, 0.35, (l, n) => voiceSnare(l, 0, n.velocity)),
  // Ghost notes are `snare: 0.22`; the snare's noise decay depends on velocity.
  one("drums", "snare-ghost", 0.22, 0.35, (l, n) => voiceSnare(l, 0, n.velocity)),
  one("hats", "hat", 1, 0.1, (l, n) => voiceHat(l, 0, n.velocity, false)),
  one("hats", "hat-open", 1, 0.35, (l, n) => voiceHat(l, 0, n.velocity, true)),
  one("vinyl", "pop", 1, 0.05, (l, n) => voicePop(l, 0, n.velocity)),
  ...keysPitches.flatMap((midi) =>
    keysVelocities.map((velocity) => ({
      source: `keys-${midi}-v${Math.round(velocity * 100)}`,
      layer: "keys", voice: "keys", midi, velocity, hold: keysHold, seconds: keysHold + 1,
      // One electric-piano note; the composer plays the chord and its roll.
      play: (l, n) => epNote(l, 0, n.midi, n.velocity, n.hold),
    })),
  ),
  ...bassPitches.map((midi) => ({
    source: `bass-${midi}`, layer: "bass", voice: "bass", midi, velocity: 1, hold: bassHold, seconds: bassHold + 0.4,
    play: (l, n) => voiceBass(l, 0, n.velocity, n.midi, n.hold),
  })),
  ...melodyPitches.map((midi) => ({
    source: `melody-${midi}`, layer: "melody", voice: "melody", midi, velocity: 1, hold: melodyHold,
    seconds: melodyHold + 1.2,
    play: (l, n) => voiceMelody(l, 0, n.velocity, n.midi, n.hold),
  })),
];

/** Runs `startVinyl` into `layer` and keeps only the filter chain at index `spec.keep`: `startVinyl` makes the
 * hiss filter first, then the rumble filter, then the crackle filter. The prototype's noise buffer is 2 s, so the
 * hiss would repeat every 2 s; a noise buffer as long as the loop makes the bed repeat only at its seam. */
function vinylBed(layer, spec) {
  noise = ctx.createBuffer(1, ctx.sampleRate * spec.loop, ctx.sampleRate);
  const data = noise.getChannelData(0);
  for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
  const filters = [];
  const make = ctx.createBiquadFilter.bind(ctx);
  ctx.createBiquadFilter = () => {
    const filter = make();
    filters.push(filter);
    return filter;
  };
  const vinyl = L.vinyl;
  L.vinyl = { ...vinyl, in: layer.in };
  startVinyl();
  L.vinyl = vinyl;
  delete ctx.createBiquadFilter;
  if (filters.length !== 3) throw new Error(`startVinyl made ${filters.length} filters, not 3`);
  filters.forEach((filter, i) => i !== spec.keep && filter.disconnect());
}

/** Loops of `loop` seconds, rendered after `warmup` seconds so that the filters have settled. */
export const beds = [
  { source: "vinyl-hiss", layer: "vinyl-hiss", keep: 0, loop: 32, warmup: 1, play: vinylBed },
  { source: "vinyl-rumble", layer: "vinyl-rumble", keep: 1, loop: 32, warmup: 1, play: vinylBed },
];
