// Original, deterministic foley. Regenerate with node scripts/table-sounds.mjs.
// Ship PCM so neither client needs a synthesizer or a network connection.
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";

const dir = "apps/chips/public/sounds";
mkdirSync(dir, { recursive: true });
const rate = 44100;
const tau = Math.PI * 2;
let seed, samples;
function random() {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
  return seed / 4294967296;
}

function layer(at, length, signal) {
  const offset = Math.round(at * rate);
  for (let i = 0; i < length * rate; i++)
    samples[offset + i] += signal(i / rate);
}

// A short strike excites several inharmonic modes. Higher modes die first.
function strike(at, gain, pitch, modes) {
  for (const [freq, level, decay] of modes) {
    const hz = pitch * freq * (0.985 + random() * 0.03);
    const phase = (random() - 0.5) * 1.6;
    layer(
      at,
      decay * 6,
      (t) =>
        gain *
        level *
        Math.sin(tau * hz * t + phase) *
        Math.min(1, t * 5400) *
        Math.exp(-t / decay),
    );
  }
}

// A moving band of noise with irregular contact pressure for paper and baize.
function brush(at, gain, length, low, high, attack = 0.24) {
  let bass = 0,
    treble = 0,
    ripple = 0;
  const lp = 1 - Math.exp((-tau * low) / rate);
  layer(at, length, (t) => {
    const u = t / length;
    const white = 2 * random() - 1;
    bass += lp * (white - bass);
    treble +=
      (1 - Math.exp((-tau * high * (1.2 - u * 0.75)) / rate)) *
      (white - treble);
    ripple += 0.017 * (random() - 0.5 - ripple);
    const pressure = u < attack ? u / attack : (1 - u) / (1 - attack);
    return gain * (treble - bass) * (1 + ripple * 6) * pressure ** 1.5;
  });
}

const ceramic = [
  [918, 0.36, 0.005],
  [1580, 0.44, 0.004],
  [2540, 0.63, 0.0065],
  [3660, 0.35, 0.004],
  [4820, 0.18, 0.003],
  [7590, 0.13, 0.002],
];
const wood = [
  [171, 0.52, 0.027],
  [326, 0.52, 0.017],
  [514, 0.32, 0.015],
  [842, 0.19, 0.011],
  [1261, 0.2, 0.008],
  [2132, 0.12, 0.003],
];
function knock(at, gain, pitch = 1) {
  strike(at, gain, pitch, wood);
  brush(at, gain * 2.1, 0.035, 115, 2450, 0.035);
}
function chip(at, gain, pitch = 1) {
  strike(at, gain, pitch, ceramic);
  brush(at, 1.47 * gain, 0.013, 570, 8750, 0.035);
  strike(at + 0.002, gain * 0.5, 1.58, wood);
  brush(at, gain * 1.6, 0.028, 150, 1550, 0.06);
  strike(at + 0.011 + random() * 0.008, gain * 0.33, pitch * 1.09, ceramic);
}
function spill(at, count, duration, gain) {
  for (let i = 0; i < count; i++) {
    const u = (i + random() * 0.85) / count;
    chip(
      at + u ** 1.42 * duration,
      gain * (1 - 0.54 * u) * (0.65 + 0.45 * random()),
      0.78 + 0.45 * random(),
    );
  }
}
function card(at, gain, speed = 1) {
  const len = 0.109 / speed;
  brush(at, gain * 0.87, len, 910, 8500, 0.37);
  brush(at + 0.01, gain * 1.75, len * 0.88, 180, 1900, 0.5);
  const edge = at + len * 0.68;
  strike(edge, gain, speed, [
    [361, 0.57, 0.017],
    [678, 0.51, 0.012],
    [1094, 0.41, 0.007],
  ]);
  brush(edge, gain * 1.65, 0.021, 350, 6700, 0.035);
  brush(edge + 0.019, gain * 0.51, 0.039, 1540, 6750, 0.04);
}

const cues = {
  chip: () => chip(0.003, 0.88, 1.07),
  begin() {
    chip(0, 0.9, 1.11);
    chip(0.082, 1, 0.94);
    card(0.118, 0.9, 1.05);
    card(0.212, 0.85, 1.23);
  },
  check() {
    knock(0, 0.8, 1.07);
    knock(0.106, 1, 0.96);
  },
  fold() {
    brush(0, 1, 0.205, 235, 3350, 0.14);
    brush(0.02, 0.69, 0.191, 2000, 10500, 0.29);
    strike(0.019, 0.32, 0.85, wood);
    brush(0.139, 0.55, 0.075, 660, 5800, 0.28);
  },
  call() {
    brush(0, 0.96, 0.08, 290, 2600);
    chip(0.034, 0.94, 0.97);
    chip(0.086, 0.68, 1.08);
  },
  raise() {
    knock(0.008, 0.53, 1.13);
    chip(0.012, 1, 0.86);
    spill(0.043, 6, 0.162, 0.93);
    chip(0.192, 0.78, 1.13);
  },
  allin() {
    brush(0, 1.55, 0.257, 160, 3250, 0.5);
    spill(0, 7, 0.135, 0.59);
    knock(0.137, 1.7, 0.83);
    spill(0.136, 18, 0.221, 1.03);
    chip(0.368, 0.53, 0.91);
  },
  deal: () => card(0, 1),
  flop() {
    card(0, 0.85, 1.13);
    card(0.083, 0.84, 1.29);
    card(0.156, 1, 0.94);
  },
  reveal() {
    brush(0, 0.98, 0.12, 410, 7950, 0.6);
    card(0.042, 1.05, 1.35);
    card(0.137, 1, 1.03);
    knock(0.218, 0.51, 1.4);
  },
  payout() {
    spill(0, 13, 0.19, 0.72);
    brush(0.067, 1.38, 0.338, 150, 2650, 0.4);
    spill(0.218, 9, 0.22, 0.8);
    chip(0.422, 1, 0.91);
    chip(0.511, 0.84, 1.11);
  },
  undo() {
    brush(0, 1, 0.124, 210, 4800, 0.83);
    chip(0.107, 0.52, 0.77);
  },
};

function render(name, build) {
  seed = 0x51ac;
  for (const c of name) seed = Math.imul(seed ^ c.charCodeAt(0), 16777619);
  samples = new Float64Array(rate);
  build();

  // Early reflections around a small wooden table, then a soft peak limiter.
  let end = 0,
    peak = 0;
  for (let i = 0; i < samples.length; i++) {
    for (const [delay, gain] of [
      [211, 0.117],
      [433, -0.074],
      [801, 0.047],
    ]) {
      if (i >= delay) samples[i] += samples[i - delay] * gain;
    }
    const magnitude = Math.abs(samples[i]);
    peak = Math.max(peak, magnitude);
    if (magnitude > 0.001) end = i;
  }
  const frames = Math.min(samples.length, end + 480);
  const pcm = Buffer.alloc(44 + frames * 2);
  pcm.write("RIFF", 0);
  pcm.writeUInt32LE(pcm.length - 8, 4);
  pcm.write("WAVEfmt ", 8);
  pcm.writeUInt32LE(16, 16);
  pcm.writeUInt16LE(1, 20);
  pcm.writeUInt16LE(1, 22);
  pcm.writeUInt32LE(rate, 24);
  pcm.writeUInt32LE(rate * 2, 28);
  pcm.writeUInt16LE(2, 32);
  pcm.writeUInt16LE(16, 34);
  pcm.write("data", 36);
  pcm.writeUInt32LE(frames * 2, 40);
  const volume = {
    chip: 0.63,
    begin: 0.62,
    check: 0.78,
    fold: 0.29,
    call: 0.82,
    raise: 0.7,
    allin: 0.86,
    payout: 0.62,
    deal: 0.51,
    flop: 0.48,
    reveal: 0.61,
    undo: 0.43,
  }[name];
  for (let i = 0; i < frames; i++) {
    const fade = Math.min(1, (frames - i - 1) / 441);
    const out = volume * Math.tanh((1.85 * samples[i]) / peak) * fade;
    pcm.writeInt16LE(Math.round(out * 32767), 44 + i * 2);
  }
  writeFileSync(join(dir, name + ".wav"), pcm);
}

for (const [name, build] of Object.entries(cues)) render(name, build);
