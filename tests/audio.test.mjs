import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { init, play, view } from "../apps/chips/src/engine.ts";
import {
  actionSounds,
  prepareAudio,
  playSound,
  previewSound,
  stopAudio,
} from "../apps/chips/src/audio.ts";

const files = "apps/chips/public/sounds/";
const names =
  "chip begin check call raise allin fold flop deal reveal payout undo";

test("every table effect is audible, short, unclipped mono PCM", async () => {
  for (const cue of names.split(" ")) {
    const wav = await readFile(files + cue + ".wav");
    assert.equal(wav.toString("ascii", 0, 4), "RIFF");
    assert.equal(wav.toString("ascii", 8, 16), "WAVEfmt ");
    assert.equal(wav.readUInt16LE(20), 1);
    assert.equal(wav.readUInt16LE(22), 1);
    assert.equal(wav.readUInt32LE(24), 44100);
    assert.equal(wav.readUInt16LE(34), 16);
    assert.equal(wav.readUInt32LE(40), wav.length - 44);
    const frames = (wav.length - 44) / 2;
    assert.ok(frames > 4410 && frames < 35280, cue);
    let energy = 0,
      peak = 0;
    for (let i = 44; i < wav.length; i += 2) {
      const sample = wav.readInt16LE(i) / 32768;
      energy += sample * sample;
      peak = Math.max(peak, Math.abs(sample));
    }
    assert.ok(Math.sqrt(energy / frames) > 0.025 && peak < 0.99, cue);
    assert.equal(wav.readInt16LE(wav.length - 2), 0);
  }
});

test("physical and digital hands use the public action and street change", async () => {
  await init(await readFile("apps/chips/public/stackon.wasm"));
  const hand = (deck = null) => ({
    stacks: [1000, 1000],
    small: 5,
    big: 10,
    button: 0,
    deck,
    actions: [],
  });
  let h = hand();
  function action(a, ...cues) {
    const before = view(h);
    h = play(h, a);
    assert.deepEqual(actionSounds(a, before, view(h)), cues);
  }
  const call = (seat) => ({ type: "call", seat });
  action(call(0), "call");
  action(call(1), "check");
  action({ type: "deal" }, "flop");
  action({ type: "raise", seat: 1, to: 20 }, "raise");
  action({ type: "fold", seat: 0 }, "fold");
  action({ type: "pay", picks: [[1]] }, "payout");

  h = hand(Array.from({ length: 52 }, (_, i) => i));
  action(call(0), "call");
  action(call(1), "check", "flop");
  action(call(1), "check");
  action(call(0), "check", "deal");
  action({ type: "raise", seat: 1, to: 990 }, "allin");
  action(call(0), "allin", "deal");
  action({ type: "show" }, "reveal");
});

test("unlock, reuse, schedule, mute during loading, retry and hide", async (t) => {
  const requests = [],
    starts = [];
  let stops = 0,
    retry = false;
  class AudioContext {
    state = "suspended";
    currentTime = 1;
    async resume() {
      this.state = "running";
    }
    async decodeAudioData(bytes) {
      return { duration: (bytes.byteLength - 44) / 88200 };
    }
    createBufferSource() {
      return {
        connect() {},
        start(at) {
          starts.push(at);
        },
        stop() {
          stops++;
          this.onended();
        },
        disconnect() {},
      };
    }
  }
  const fetch = globalThis.fetch;
  t.after(() => {
    stopAudio();
    globalThis.fetch = fetch;
    delete globalThis.AudioContext;
    delete globalThis.window;
    delete globalThis.document;
  });
  globalThis.window = globalThis;
  globalThis.document = { hidden: false };
  assert.equal(prepareAudio(), undefined);
  globalThis.AudioContext = AudioContext;
  globalThis.fetch = async (url) => {
    requests.push(url);
    if (url.endsWith("fold.wav") && !retry) {
      retry = true;
      return new Response(null, { status: 404 });
    }
    return new Response(await readFile("apps/chips/public/" + url));
  };
  assert.equal(prepareAudio().state, "running");
  await playSound(["check", "flop"]);
  assert.equal(starts.length, 2);
  assert.ok(starts[1] > starts[0] + 0.09);
  await playSound(["check"]);
  assert.equal(requests.length, 2);
  const pending = playSound(["call"]);
  previewSound(false);
  await pending;
  assert.equal(stops, 3);
  assert.equal(starts.length, 3);
  await playSound(["fold"]);
  assert.equal(starts.length, 3);
  await playSound(["fold"]);
  assert.equal(starts.length, 4);
  document.hidden = true;
  await playSound(["call"]);
  assert.equal(starts.length, 4);
});
