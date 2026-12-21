export type Action =
  | { type: "fold"; seat: number }
  | { type: "call"; seat: number }
  | { type: "raise"; seat: number; to: number }
  | { type: "show" }
  | { type: "deal" }
  | { type: "pay"; picks: number[][] };
export interface Hand {
  stacks: number[];
  button: number;
  small: number;
  big: number;
  deck: number[] | null;
  actions: Action[];
}
export type Phase = "betting" | "deal" | "reveal" | "settle" | "complete";
export type Choices = {
  seat: number;
  call: number;
  min: number;
  max: number;
  block: string | null;
};
export interface View {
  phase: Phase;
  street: number;
  players: {
    stack: number;
    paid: number;
    round: number;
    live: boolean;
    acted: number | null;
  }[];
  turn: Choices | null;
  sb: number;
  bb: number;
  high: number;
  step: number;
  board: number[];
  pots: {
    pots: { amount: number; eligible: number[] }[];
    refunds: number[];
  } | null;
  winners: number[][];
  shown: (number[] | null)[];
  ranks: (number | null)[];
  awards: number[];
  runout: boolean;
}

interface Exports extends WebAssembly.Exports {
  memory: WebAssembly.Memory;
  reserve: (size: number) => number;
  replay: (seat: number) => number;
  output: () => number;
}
let core: Exports;
const enc = new TextEncoder(),
  dec = new TextDecoder();
export async function init(bytes: ArrayBuffer) {
  const wasm = await WebAssembly.instantiate(bytes);
  core = wasm.instance.exports as Exports;
}

function run(hand: Hand, seat: number): View | number[] {
  const data = enc.encode(JSON.stringify(hand));
  const start = core.reserve(data.length);
  new Uint8Array(core.memory.buffer, start, data.length).set(data);
  const size = core.replay(seat);
  const answer = JSON.parse(
    dec.decode(new Uint8Array(core.memory.buffer, core.output(), size)),
  );
  if (typeof answer === "string") throw new Error(answer);
  return answer;
}

export const view = (hand: Hand) => run(hand, -1) as View;
export const peek = (hand: Hand, seat: number) => run(hand, seat) as number[];
export const play = (hand: Hand, action: Action) => ({
  ...hand,
  actions: [...hand.actions, action],
});

// Unbiased Fisher–Yates. Keep the actual permutation for same-device recovery only.
export function shuffle() {
  const cards = Array.from({ length: 52 }, (_, i) => i);
  const rnd = new Uint32Array(1);
  for (let n = 52; n > 1; n--) {
    const limit = Math.floor(2 ** 32 / n) * n;
    do {
      crypto.getRandomValues(rnd);
    } while (rnd[0] >= limit);
    const i = rnd[0] % n;
    [cards[n - 1], cards[i]] = [cards[i], cards[n - 1]];
  }
  return cards;
}
