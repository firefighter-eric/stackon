// Small, original impact sounds, triggered only by a user gesture.
let context: AudioContext | undefined;
export function clink(many = false) {
  if (!window.AudioContext) return;
  try {
    const audio = (context ??= new AudioContext());
    if (audio.state === "suspended") void audio.resume().catch(() => {});
    const n = Math.floor(audio.sampleRate * 0.045);
    const buffer = audio.createBuffer(1, n, audio.sampleRate);
    const samples = buffer.getChannelData(0);
    for (let i = 0; i < n; i++) {
      const t = i / audio.sampleRate;
      samples[i] =
        0.14 *
        (Math.sin(t * 14800) +
          0.5 * Math.sin(t * 21000) +
          0.9 * (Math.random() - 0.5)) *
        Math.exp(-125 * t);
    }
    for (let i = 0; i < (many ? 4 : 1); i++) {
      const node = audio.createBufferSource();
      node.buffer = buffer;
      node.playbackRate.value = 0.76 + Math.random() * 0.4;
      node.connect(audio.destination);
      node.start(audio.currentTime + i * 0.043);
    }
  } catch {
    /* Audio is optional on shared tablets. */
  }
}
