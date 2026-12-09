// The Techno prototype's voices: what to render and how to call the prototype's own functions.
// Line numbers refer to prototypes/techno/tunerr-techno.html.
//
// Each `play(layer, spec)` runs inside the prototype page after `setup`, with the page's globals in scope.
// `layer.in` goes straight to the output and `layer.delayIn` goes nowhere, so every voice renders dry.
// The page functions are sent as source text, so `play` uses no module constants: everything comes through `spec`.

export const page = "techno/tunerr-techno.html";

/** Runs in the page before each render. `initAudio` builds the prototype's graph on the offline context, which
 * sets `ctx`, `noise`, `bus`, `hp` and `reverb`. `withState` sets the globals a voice reads, calls `fn` and puts
 * them back. `tempo` is the `#tempo` input; `root` is the `PROG[chordIdx]` root, so that root + note is the pitch. */
export function setup(offline) {
  window.AudioContext = function () {
    return offline;
  };
  initAudio();
  window.withState = (state, fn) => {
    const saved = { energy, bar, step, chordIdx, bassCutoff, acidPrev, tempo: $("#tempo").value };
    energy = state.energy ?? energy;
    bar = state.bar ?? 0;
    step = 0;
    chordIdx = state.chordIdx ?? 0;
    const chord = PROG[chordIdx];
    const savedRoot = chord.root;
    chord.root = state.root ?? chord.root;
    $("#tempo").value = state.tempo ?? saved.tempo;
    acidPrev = null;
    if (state.cutoff !== undefined) bassCutoff = () => state.cutoff;
    try {
      fn();
    } finally {
      ({ energy, bar, step, chordIdx, bassCutoff, acidPrev } = saved);
      chord.root = savedRoot;
      $("#tempo").value = saved.tempo;
    }
  };
}

// Energy steps of the open hat (263) and the chords (287): the filter and the decay follow `energy`.
const energies = [0.2, 0.45, 0.7, 0.95];
// Base cutoffs in Hz, one per brightness step: the bass `bassCutoff` (276) and the acid `cut` (310). The voices
// run at 112 BPM, the slowest tempo, which gives the longest bass and acid notes.
const bassCutoffs = [160, 270, 450, 750];
const acidCutoffs = [400, 800, 1500, 2800];
// Bass roots (276 to 286): the chord roots 29, 33, 38 plus 0, 7, 10 and 12 lie within 2 semitones of these.
const bassMidis = [29, 33, 37, 41, 45, 49];
// Acid pitches (304 to 314): root + 24 + 0 to 15 lie within 2 semitones of these.
const acidMidis = [53, 57, 61, 65, 69, 73, 77];
// The chords of `PROG` (141 to 146): the index of each.
const chords = [["am7", 0], ["fmaj7", 2], ["dm7", 3]];
// A riser lasts 32 steps (a 2-bar build of 16 steps) plus the 0.02 s of `riser` (317).
const riserSeconds = (tempo) => (32 * 60) / (4 * tempo) + 0.02;

const one = (layer, source, velocity, seconds, play, extra = {}) => ({
  source, layer, voice: source, velocity, seconds, play, ...extra,
});
const brightness = (n) => `b${n}`;

/** Short notes. `velocity` is the `v` the voice is called with; the file is then divided by it, so the composer
 * passes the prototype's `v` as the note's level. */
export const notes = [
  one("kick", "kick", 1, 0.6, (l, n) => voiceKick(l, 0, n.velocity)), // 255
  // Four takes of the closed hat; each draws its own noise offset (`noiseSrc`), so they differ (263).
  ...[1, 2, 3, 4].map((take) =>
    one("hats", `hat-${take}`, 1, 0.1, (l, n) => voiceHat(l, 0, n.velocity, false)),
  ),
  ...energies.map((energy, n) =>
    one("hats", `hat-open-${brightness(n)}`, 1, 0.5, (l, s) =>
      withState({ energy: s.energy }, () => voiceHat(l, 0, s.velocity, true)), { energy }), // 263
  ),
  // The crash and the risers write to `bus` and `reverb` (325, 317): `bus` becomes the layer input and `reverb`
  // goes nowhere. They are their own Element, not part of Hats.
  one("build", "crash", 1, 2, (l) => {
    bus = l.in;
    reverb = ctx.createGain();
    crash(0);
  }),
  // A riser fades in from -80 dB, so `keepStart` keeps the whole clip: the composer picks it by its length.
  ...[112, 126, 142].map((tempo) =>
    one("build", `riser-${tempo}`, 1, riserSeconds(tempo), (l, n) => {
      bus = l.in;
      reverb = ctx.createGain();
      riser(0, n.seconds - 0.02);
    }, { keepStart: true }),
  ),
  one("clap", "clap-1", 1, 0.4, (l, n) => voiceClap(l, 0, n.velocity)), // 268
  one("clap", "clap-2", 1, 0.4, (l, n) => voiceClap(l, 0, n.velocity)),
  one("perc", "rim", 1, 0.15, (l, n) => voicePerc(l, 0, n.velocity, { kind: "rim" })), // 297
  ...[0, 3, 7].map((pitch) =>
    one("perc", `tom-${pitch}`, 1, 0.4, (l, n) => voicePerc(l, 0, n.velocity, { kind: "tom", pitch: n.pitch }), { pitch }),
  ),
  ...bassCutoffs.flatMap((cutoff, n) =>
    bassMidis.flatMap((midi) =>
      [0.65, 0.95].map((velocity) => ({
        source: `bass-${brightness(n)}-${midi}-v${Math.round(velocity * 100)}`,
        layer: "bass", voice: `bass-${brightness(n)}`, midi, velocity, cutoff, seconds: 0.5, // 276 to 286
        // A note lasts `0.85` steps (278); the filter closes from 2 to 5 times `cut` down to `cut` (281).
        play: (l, s) => withState({ tempo: 112, root: s.midi, cutoff: s.cutoff }, () => voiceBass(l, 0, s.velocity, 0)),
      })),
    ),
  ),
  ...chords.flatMap(([name, chordIdx]) =>
    energies.map((energy, n) =>
      one("stab", `stab-${name}-${brightness(n)}`, 1, 0.6, (l, s) =>
        withState({ energy: s.energy, chordIdx: s.chordIdx }, () => voiceStab(l, 0, s.velocity)), { energy, chordIdx }), // 287
    ),
  ),
  ...acidCutoffs.flatMap((cutoff, n) =>
    acidMidis.flatMap((midi) =>
      [0.6, 1].map((velocity) => ({
        source: `acid-${brightness(n)}-${midi}-v${Math.round(velocity * 100)}`,
        layer: "acid", voice: `acid-${brightness(n)}`, midi, velocity, cutoff, seconds: 0.7, // 304 to 314
        // A slide note lasts 1.9 steps (305), the longest. With no note before it, it makes no glide (306). With
        // energy 1, `cut` is 300 + 2600 × (0.5 + 0.5 × sin(phase)); the bar sets the phase so that `cut` is the base.
        play: (l, s) => {
          const phase = Math.asin((2 * (s.cutoff - 300)) / 2600 - 1);
          withState({ tempo: 112, energy: 1, bar: (phase * 12) / (2 * Math.PI), root: s.midi - 24 }, () =>
            voiceAcid(l, 0, s.velocity, { note: 0, slide: true }),
          );
        },
      })),
    ),
  ),
];

export const beds = [];
