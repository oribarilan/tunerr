// The Jam prototype's voices: what to render and how to call the prototype's own functions.
//
// Each `play(layer, spec)` runs inside the prototype page after `setup`, with the page's globals in scope, so it
// cannot use anything defined in this module. `layer.in` goes straight to the output and `layer.delayIn` goes
// nowhere, so every voice renders dry: no reverb, echo, keys tremolo LFO or level wander. The page's voices write to
// `layer.vin`, so each `play` passes `{ ...layer, vin: layer.in }`. Lengths come from the prototype's sequencer
// (`playBass`, `playKeys`, `playLead`), whose step is `stepDur()`, a sixteenth note.

export const page = "music/jam.html";

/** Runs in the page before each render. `initAudio` builds the prototype's graph on the offline context, which
 * sets the globals `ctx`, `noise` and `pulse`. The prototype's own graph ends in `master`, whose gain stays 0. */
export function setup(offline) {
  window.AudioContext = function () {
    return offline;
  };
  initAudio(offline);
}

// A step is a sixteenth note at 92 BPM.
const step = 60 / 92 / 4;

/** `from` to `to`, one MIDI note every 4 semitones. The renderer shifts each by at most 2 semitones. */
const every4 = (from, to) => Array.from({ length: (to - from) / 4 + 1 }, (_, i) => from + 4 * i);

const one = (layer, voice, velocity, seconds, play, source = voice, extra = {}) => ({
  source, layer, voice, velocity, seconds, play, ...extra,
});
const pct = (v) => Math.round(v * 100);

/** One drum hit: `call` is the voice's name in the page. */
const hit = (voice, velocity, seconds, call, source = voice) =>
  one("drums", voice, velocity, seconds, call, source);

/** Pitched notes: one source per MIDI note and velocity. */
const pitched = (layer, voice, midis, velocities, seconds, play, extra = {}) =>
  midis.flatMap((midi) =>
    velocities.map((velocity) => ({
      source: `${voice}-${midi}${velocities.length > 1 ? `-v${pct(velocity)}` : ""}`,
      layer, voice, midi, velocity, seconds, play, ...extra,
    })),
  );

// The bass holds 4 steps × 0.92 and stops 0.3 s after the hold (`end = t + dur + 0.3`).
const bassHold = 4 * step * 0.92;
// Bass brightness: `cut = 260 + 700 v + 500 energy`, so the page's `energy` is `(cut - 960) / 500` at v 1.
const bassBrightness = [500, 800, 1100, 1400];
const bass = (voice, extra) =>
  pitched("bass", voice, every4(26, 50), [1], bassHold + 0.6, (l, n) => {
    const saved = energy;
    energy = (n.cut - 960) / 500;
    try {
      voiceBass({ ...l, vin: l.in }, 0, n.velocity, n.midi, n.hold, n.dead, n.slide);
    } finally {
      energy = saved;
    }
  }, { hold: bassHold, ...extra });

// The keys hold 16 steps and ring 1.5 s past the hold (`stop = t + dur + 1.5`).
const keysHold = 16 * step;
// The leads: the guitar stops 0.4 s and the horn 0.5 s after the hold. The vibrato rate is `5.2 + R() × 0.8` and
// `4.8 + R() × 0.5`; each file takes the middle of its range.
const leadHold = 8 * step * 0.95;

/** The guitar goes through the amp drive that `initAudio` builds in front of `L.guitar.in`, without the echo. */
const guitar = (voice, midis, velocities, hold, extra = {}) =>
  pitched("guitar", voice, midis, velocities, hold + 0.8, (l, n) => {
    const pre = ctx.createGain(), shaper = ctx.createWaveShaper(), post = ctx.createGain();
    const curve = new Float32Array(1024);
    pre.gain.value = 2.5; post.gain.value = 0.8;
    for (let i = 0; i < 1024; i++) curve[i] = Math.tanh(2.2 * (i / 511.5 - 1));
    shaper.curve = curve; pre.connect(shaper); shaper.connect(post); post.connect(l.in);
    const vibrato0 = vibrato;
    vibrato = (t, rate, ...rest) => vibrato0(t, n.rate, ...rest);
    try {
      voiceGuitar({ ...l, vin: pre }, 0, n.midi, n.velocity, n.hold, n.bend);
    } finally {
      vibrato = vibrato0;
    }
  }, { hold, ...extra });

const horn = (voice, midis, velocities, hold, extra = {}) =>
  pitched("horn", voice, midis, velocities, hold + 1, (l, n) => {
    const vibrato0 = vibrato;
    vibrato = (t, rate, ...rest) => vibrato0(t, n.rate, ...rest);
    try {
      voiceHorn({ ...l, vin: l.in }, 0, n.midi, n.velocity, n.hold, n.fall);
    } finally {
      vibrato = vibrato0;
    }
  }, { hold, ...extra });

// The guitar and horn render at one velocity (0.75): at two the folder is 8.5 MB, over the 8 MB limit.

/** Short notes. `velocity` is the `v` the voice is called with; the file is then divided by it, so the composer
 * passes the prototype's `v` as the note's level. */
export const notes = [
  hit("kick", 1, 0.7, (l, n) => voiceKick({ ...l, vin: l.in }, 0, n.velocity)),
  // The snare's decay follows its velocity (`0.08 + 0.14 v`), so it has a soft and a hard copy.
  ...[0.2, 0.9].map((v) => hit("snare", v, 0.6, (l, n) => voiceSnare({ ...l, vin: l.in }, 0, n.velocity), `snare-v${pct(v)}`)),
  hit("rim", 1, 0.3, (l, n) => voiceSnare({ ...l, vin: l.in }, 0, n.velocity, true)),
  // The closed hat's length follows its velocity (`0.03 + 0.025 v`).
  ...[0.3, 0.75].map((v) => hit("hat", v, 0.3, (l, n) => voiceHat({ ...l, vin: l.in }, 0, n.velocity, false), `hat-v${pct(v)}`)),
  hit("hat-open", 0.6, 0.6, (l, n) => voiceHat({ ...l, vin: l.in }, 0, n.velocity, true)),
  hit("crash", 0.8, 2.6, (l, n) => voiceCrash({ ...l, vin: l.in }, 0, n.velocity)),
  ...[0, 1, 2].map((i) =>
    one("drums", `tom-${i}`, 0.7, 0.6, (l, n) => voiceTom({ ...l, vin: l.in }, 0, n.velocity, n.tom), `tom-${i}`, { tom: i }),
  ),

  ...bassBrightness.flatMap((cut, i) => bass(`bass-b${i}`, { cut })),
  ...bass("bass-dead", { cut: 960, dead: true }),
  ...bass("bass-slide", { cut: 950, slide: true }),

  // The clav's brightness and length follow its velocity: the four steps of the brightness dial.
  ...pitched("clav", "clav", every4(64, 84), [0.4, 0.6, 0.8, 1], 0.6, (l, n) =>
    voiceClav({ ...l, vin: l.in }, 0, n.midi, n.velocity, false)),
  ...pitched("clav", "clav-mute", every4(64, 84), [1], 0.4, (l, n) =>
    voiceClav({ ...l, vin: l.in }, 0, n.midi, n.velocity, true)),

  // The page routes `L.keys.vin` through the tremolo, a gain of 0.82 that an LFO moves by 0.18 (jam.html:386). The
  // keys keep its 0.82; the app plays the LFO as the scene's tremolo.
  ...pitched("keys", "keys", every4(52, 72), [0.45, 0.85], keysHold + 1.7, (l, n) => {
    const trem = ctx.createGain();
    trem.gain.value = 0.82;
    trem.connect(l.in);
    voiceKeys({ ...l, vin: trem }, 0, n.midi, n.velocity, n.hold);
  }, { hold: keysHold }),

  ...guitar("guitar", every4(60, 92), [0.75], 0.22, { rate: 5.6 }),
  ...guitar("guitar-vib", every4(60, 92), [0.75], leadHold, { rate: 5.6 }),
  ...guitar("guitar-bend1", every4(60, 92), [0.75], leadHold, { rate: 5.6, bend: 1 }),
  ...guitar("guitar-bend2", every4(60, 92), [0.75], leadHold, { rate: 5.6, bend: 2 }),

  ...horn("horn", every4(52, 84), [0.75], 0.25, { rate: 5.05 }),
  ...horn("horn-vib", every4(52, 84), [0.75], leadHold, { rate: 5.05 }),
  ...[0.3, 0.55, 0.85].flatMap((hold) =>
    horn(`horn-fall-${pct(hold)}`, every4(52, 84), [0.75], hold, { rate: 5.05, fall: true })),
];

/** The Jam scene has no beds. */
export const beds = [];
