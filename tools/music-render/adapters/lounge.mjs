// The Lounge prototype's voices: what to render and how to call the prototype's own functions.
//
// Each `play(layer, spec)` runs inside the prototype page after `setup`, with the page's globals in scope.
// `layer.in` goes straight to the output and `layer.delayIn` goes nowhere, so every voice renders dry. The vibes
// motor tremolo is not rendered. Velocities and lengths come from the prototype's sequencer (`scheduleStep`).

export const page = "music/lounge.html";

/** Runs in the page before each render. `initAudio` builds the prototype's graph on the offline context, which
 * sets the globals `ctx` and `noise`. The prototype's own graph ends in `master`, whose gain stays 0, so only
 * the voice under test is heard. */
export function setup(offline) {
  window.AudioContext = function () {
    return offline;
  };
  initAudio();
}

// The tempi of the sweeps: a sweep lasts one beat, 60 / bpm s (`voiceSweep(L.brushes, t, sd * 2, …)`).
const tempi = [110, 124, 140];
// Bass and vibes hold in steps of the slowest tempo, 110 BPM: a step lasts 60 / 110 / 2 s.
const step = 60 / 110 / 2;
// Bass holds at most 5 steps × 0.92 and stops 0.4 s after the hold.
const bassHold = 5 * step * 0.92;
// Vibes hold at most one bar of 16 steps and ring 1.6 s after the hold.
const vibesHold = 16 * step;

/** `from` to `to`, one MIDI note every 4 semitones. The renderer shifts each by at most 2 semitones. */
const every4 = (from, to) => Array.from({ length: (to - from) / 4 + 1 }, (_, i) => from + 4 * i);

const one = (layer, voice, velocity, seconds, play, source = voice) => ({
  source, layer, voice, velocity, seconds, play,
});

/** Short notes. `velocity` is the `v` the voice is called with; the file is then divided by it, so the composer
 * passes the prototype's `v` as the note's level. */
export const notes = [
  one("brushes", "kick", 0.6, 0.5, (l, n) => voiceKick(l, 0, n.velocity)),
  // The tap's noise decay follows its velocity (0.09 + 0.06 v), so it has a soft and a hard copy.
  ...[0.3, 0.7].map((velocity) =>
    one("brushes", "tap", velocity, 0.3, (l, n) => voiceTap(l, 0, n.velocity), `tap-v${Math.round(velocity * 100)}`),
  ),
  // Two takes of each sweep: the band's slide and the noise offset are random.
  ...tempi.flatMap((bpm) =>
    ["a", "b"].map((take) => ({
      ...one("brushes", `sweep-${bpm}${take}`, 1, 60 / bpm + 0.15, (l, n) => voiceSweep(l, 0, n.beat, n.velocity)),
      beat: 60 / bpm,
    })),
  ),
  one("rim", "rim", 0.7, 0.2, (l, n) => voiceRim(l, 0, n.velocity)),
  ...every4(40, 72).map((midi) => ({
    source: `guitar-${midi}`, layer: "guitar", voice: "guitar", midi, velocity: 1, seconds: 1.3,
    // The guitar's body EQ sits in front of the layer; the string is variant 0 of `ksBuffer`, which the cache
    // holds under both variants, and a 1.2 s hold rings the whole buffer.
    play: (l, n) => {
      const body = ctx.createBiquadFilter(), top = ctx.createBiquadFilter();
      body.type = "peaking"; body.frequency.value = 180; body.Q.value = 1.2; body.gain.value = 5;
      top.type = "highshelf"; top.frequency.value = 3000; top.gain.value = -7;
      body.connect(top); top.connect(l.in);
      ksCache.clear();
      const string = ksBuffer(n.midi, 0);
      ksCache.set(n.midi * 2 + 1, string);
      pluckNote({ in: body }, 0, n.midi, n.velocity, 1.2);
    },
  })),
  ...every4(36, 52).map((midi) => ({
    source: `bass-${midi}`, layer: "bass", voice: "bass", midi, velocity: 1, hold: bassHold, seconds: bassHold + 0.4,
    play: (l, n) => voiceBass(l, 0, n.velocity, n.midi, n.hold),
  })),
  ...every4(66, 86).map((midi) => ({
    source: `vibes-${midi}`, layer: "vibes", voice: "vibes", midi, velocity: 1, hold: vibesHold,
    seconds: vibesHold + 1.6,
    play: (l, n) => voiceVibes(l, 0, n.velocity, n.midi, n.hold),
  })),
];

/** The Lounge scene has no beds. */
export const beds = [];
