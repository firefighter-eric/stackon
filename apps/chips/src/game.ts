import {
  play,
  shuffle,
  view,
  type Action,
  type Hand,
  type View,
} from "./engine.ts";
export const fmt = (value: number) => value.toLocaleString("en-US");
export const streets = ["翻牌前", "翻牌", "转牌", "河牌"];
export const cardFaces = [
  "2",
  "3",
  "4",
  "5",
  "6",
  "7",
  "8",
  "9",
  "10",
  "J",
  "Q",
  "K",
  "A",
];
export const suits = ["♠", "♥", "♦", "♣"];
const cardLabel = (card: number) =>
  suits[Math.floor(card / 13)] + cardFaces[card % 13];
const boardLog = (board: number[]) =>
  "公共牌 · " + board.map(cardLabel).join(" ");
export const ranks = [
  "高牌",
  "一对",
  "两对",
  "三条",
  "顺子",
  "同花",
  "葫芦",
  "四条",
  "同花顺",
];
export type Player = {
  name: string;
  balance: number;
  buy: number;
  paused: boolean;
  flipped: boolean;
  id: number;
};
export type Settings = {
  players: Player[];
  button: number;
  small: number;
  big: number;
  start: number;
  digital: boolean;
  around: boolean;
  sound: boolean;
};
export type Session = {
  schema: 1;
  rev: number;
  config: Settings;
  hand: Hand | null;
  num: number;
  left: Player[];
  history: string[];
  events: string[];
  undo: number[];
  closed: boolean;
  endedAt?: number;
};

export function tableRecord(s: Session) {
  if (!s.closed || s.hand) throw new Error("只能归档已结束的牌桌");
  const { players, digital, small, big } = s.config;
  return {
    rev: s.rev,
    endedAt: s.endedAt,
    num: s.num,
    left: s.left,
    config: { players, digital, small, big },
    history: [...s.history, ...s.events],
  };
}
export type TableRecord = ReturnType<typeof tableRecord>;
export function player(index: number, start: number, id = index): Player {
  return {
    name: "玩家 " + (index + 1),
    balance: start,
    buy: start,
    paused: false,
    flipped: false,
    id,
  };
}
export function initial(): Session {
  return {
    schema: 1,
    rev: 0,
    config: {
      players: Array.from({ length: 4 }, (_, i) => player(i, 1000)),
      button: 0,
      small: 5,
      big: 10,
      start: 1000,
      digital: false,
      around: true,
      sound: true,
    },
    num: 0,
    hand: null,
    left: [],
    history: [],
    events: [],
    undo: [],
    closed: false,
  };
}
export function validate(c: Settings) {
  if (c.players.length < 2 || c.players.length > 6) return "请选择 2–6 位玩家";
  if (
    ![c.start, c.big, c.small].every(
      (n) => Number.isInteger(n) && n > 0 && n <= 99999999,
    )
  )
    return "盲注和起始筹码应为 1–99,999,999 的整数";
  if (c.big <= c.small) return "大盲必须高于小盲";
  if (c.players.some((p) => !p.name.trim() || p.name.trim().length > 10))
    return "玩家名请填 1–10 个字";
  if (new Set(c.players.map((p) => p.name.trim())).size !== c.players.length)
    return "玩家名不能相同";
  if (
    c.players.some(
      (p) => !Number.isInteger(p.balance) || p.balance < 0 || p.balance > 1e11,
    )
  )
    return "个人筹码数量无效";
  if (c.players.filter((p) => !p.paused && p.balance > 0).length < 2)
    return "至少两人需要有筹码并在座";
  return "";
}

export function updateRoster(
  config: Settings,
  players: Player[],
  added: Record<number, number>,
) {
  const dealer = config.players[config.button].id;
  const button = Math.max(
    0,
    players.findIndex((p) => p.id === dealer),
  );
  // Removing a draft seat frees its ID for the next person who joins.
  const pending: Record<number, number> = {};
  for (const p of players) {
    if (p.id in added) pending[p.id] = added[p.id];
  }
  return { draft: { ...config, players, button }, added: pending };
}

export function nextButton(old: Settings, bb: number, config: Settings) {
  const live = config.players.filter((p) => p.balance > 0 && !p.paused);
  if (live.length < 2) return 0;
  const start = live.length === 2 ? bb : old.button;
  const prev = Array.from(
    { length: old.players.length },
    (_, k) =>
      old.players[(start - k + old.players.length) % old.players.length],
  );
  const anchor = prev
    .map((p) => config.players.findIndex((q) => q.id === p.id))
    .find((i) => i >= 0);
  const clockwise = Array.from(
    { length: config.players.length },
    (_, k) => ((anchor ?? -1) + k + 1) % config.players.length,
  ).filter((i) => live.includes(config.players[i]));
  return live.length === 2 ? clockwise[1] : clockwise[0];
}
export function start(
  s: Session,
  config: Settings,
  left: Player[] = s.left,
): Session {
  const error = validate(config);
  if (error) throw new Error(error);
  const players = config.players.map((p) => ({ ...p, name: p.name.trim() }));
  let button = config.button;
  const stacks = players.map((p) => (p.paused ? 0 : p.balance));
  if (!stacks[button]) button = stacks.findIndex((n) => n > 0);
  const hand = {
    small: config.small,
    big: config.big,
    button,
    stacks,
    deck: config.digital ? shuffle() : null,
    actions: [],
  };
  const v = view(hand);
  const events = [
    `第 ${s.num + 1} 手 · 庄家 ${players[button].name} · 盲注 ${fmt(config.small)}/${fmt(config.big)}`,
    `${players[v.sb].name} 小盲 ${v.players[v.sb].paid} · ${players[v.bb].name} 大盲 ${v.players[v.bb].paid}`,
  ];
  // A short blind may expose the board before anyone acts.
  if (v.board.length) events.push(boardLog(v.board));
  return {
    ...s,
    config: { ...config, players, button },
    hand,
    num: s.num + 1,
    left,
    events,
    undo: [],
    history: [...s.history, ...s.events],
  };
}
export function afterHand(s: Session, v: View): Settings {
  const c = s.config;
  const players = c.players.map((p, i) => ({
    ...p,
    balance: p.paused ? p.balance : v.players[i].stack,
  }));
  const next = { ...c, players };
  next.button = nextButton(c, v.bb, next);
  return next;
}

function describe(names: string[], v: View, a: Action, after: View) {
  if (a.type === "deal")
    return v.runout ? "补齐公共牌" : "已发" + streets[after.street];
  if (a.type === "show") {
    const results = after.ranks.flatMap((rank, i) =>
      rank != null && after.shown[i] ? [names[i] + " " + ranks[rank]] : [],
    );
    return ["摊牌", ...results].join(" · ");
  }
  if (a.type === "pay")
    return after.awards
      .map((award, i) => {
        const back = after.pots!.refunds[i];
        return award + back
          ? names[i] +
              (award ? " 收池 " + fmt(award) : "") +
              (back ? " 退回 " + fmt(back) : "")
          : "";
      })
      .filter(Boolean)
      .join(" · ");
  if (!("seat" in a)) throw new Error("未知动作");
  const p = after.players[a.seat];
  const delta = p.paid - v.players[a.seat].paid;
  const label =
    a.type === "fold"
      ? "弃牌"
      : delta === 0
        ? "过牌"
        : (p.stack === 0 ? "全下 " : "") +
          (a.type === "call"
            ? "跟 " + fmt(delta)
            : (v.high ? "加到 " : "下注 ") + fmt(a.to));
  return streets[v.street] + " · " + names[a.seat] + " " + label;
}

export function move(s: Session, a: Action): Session {
  if (!s.hand || s.closed) throw new Error("没有进行中的牌局");
  const before = view(s.hand);
  const hand = play(s.hand, a);
  const after = view(hand);
  const description = describe(
    s.config.players.map((p) => p.name),
    before,
    a,
    after,
  );
  // New information cannot be un-seen. A physical "deal" waits for explicit confirmation.
  const locked =
    a.type === "deal" ||
    a.type === "show" ||
    after.board.length !== before.board.length;
  const events = [...s.events, description];
  if (after.board.length > before.board.length)
    events.push(boardLog(after.board));
  return {
    ...s,
    hand,
    events,
    undo: locked ? [] : [...s.undo, s.events.length],
  };
}
export function rewind(s: Session, steps = 1): Session {
  if (!s.hand || steps < 1 || steps > s.undo.length || s.closed)
    throw new Error("无法回退");
  const hand = { ...s.hand, actions: s.hand.actions.slice(0, -steps) };
  view(hand);
  return {
    ...s,
    hand,
    undo: s.undo.slice(0, -steps),
    events: [
      ...s.events,
      "撤销 · " +
        s.undo
          .slice(-steps)
          .map((i) => s.events[i])
          .join("、"),
    ],
  };
}
export function finish(s: Session, v: View): Session {
  if (v.phase !== "complete") throw new Error("请先派彩");
  return {
    ...s,
    endedAt: Date.now(),
    hand: null,
    closed: true,
    config: afterHand(s, v),
    history: [...s.history, ...s.events],
    events: [],
    undo: [],
  };
}
export function voidAndFinish(s: Session): Session {
  if (!s.hand || s.closed || view(s.hand).phase === "complete")
    throw new Error("没有可作废的手牌");
  return {
    ...s,
    closed: true,
    endedAt: Date.now(),
    hand: null,
    history: [...s.history, ...s.events, "本手作废，退回全部投入"],
    events: [],
    undo: [],
    num: s.num - 1,
  };
}
export function newTable(previous: Session): Session {
  if (!previous.closed) throw new Error("请先结束本桌");
  const base = initial();
  const start = previous.config.start;
  return {
    ...base,
    rev: previous.rev,
    config: {
      ...previous.config,
      button: 0,
      players: previous.config.players.map((p, i) => ({
        ...player(i, start),
        name: p.name,
        flipped: p.flipped,
      })),
    },
  };
}
