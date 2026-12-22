import type { Action, View } from "./engine.ts";

export type Cue =
  | "chip"
  | "begin"
  | "check"
  | "fold"
  | "call"
  | "raise"
  | "allin"
  | "deal"
  | "flop"
  | "reveal"
  | "payout"
  | "undo";

export function actionSounds(action: Action, before: View, after: View): Cue[] {
  const deal = before.street === 0 ? "flop" : "deal";
  let primary: Cue;
  switch (action.type) {
    case "call":
      primary =
        before.turn?.call === 0
          ? "check"
          : after.players[action.seat].stack === 0
            ? "allin"
            : "call";
      break;
    case "raise":
      primary = after.players[action.seat].stack === 0 ? "allin" : "raise";
      break;
    case "fold":
      primary = "fold";
      break;
    case "show":
      primary = "reveal";
      break;
    case "pay":
      primary = "payout";
      break;
    case "deal":
      return [deal];
  }
  return after.street > before.street ? [primary, deal] : [primary];
}

let context: AudioContext | undefined;
let generation = 0;
const clips = new Map<Cue, Promise<AudioBuffer>>();
const voices = new Set<AudioBufferSourceNode>();

// iOS requires the audio context to be unlocked inside a user gesture,
// before the asynchronous IndexedDB transaction. No sound is played yet.
export function prepareAudio() {
  try {
    if (!window.AudioContext) return;
    const audio = (context ??= new AudioContext());
    if (audio.state !== "running") void audio.resume().catch(() => {});
    return audio;
  } catch {
    // Audio is optional. Losing the output device must not block a hand.
  }
}

function load(audio: AudioContext, cue: Cue) {
  const existing = clips.get(cue);
  if (existing) return existing;
  const clip = fetch("./sounds/" + cue + ".wav")
    .then((response) => {
      if (!response.ok) throw new Error("Missing sound " + cue);
      return response.arrayBuffer();
    })
    .then((bytes) => audio.decodeAudioData(bytes))
    .catch((error) => {
      clips.delete(cue);
      throw error;
    });
  clips.set(cue, clip);
  return clip;
}

export function stopAudio() {
  generation++;
  for (const voice of voices) voice.stop();
  voices.clear();
}

export async function playSound(cues: Cue[]) {
  if (!cues.length || document.hidden) return;
  const audio = prepareAudio();
  if (!audio) return;
  const id = ++generation;
  try {
    const clips = await Promise.all(cues.map((cue) => load(audio, cue)));
    if (id !== generation || document.hidden) return;
    let at = audio.currentTime;
    for (const clip of clips) {
      const node = audio.createBufferSource();
      node.buffer = clip;
      node.connect(audio.destination);
      node.onended = () => {
        voices.delete(node);
        node.disconnect();
      };
      node.start(at);
      voices.add(node);
      at += Math.max(0.09, clip.duration - 0.105);
    }
  } catch {
    // A missing clip can be retried on the next action.
  }
}

export function previewSound(enabled: boolean) {
  if (enabled) void playSound(["call"]);
  else stopAudio();
}
