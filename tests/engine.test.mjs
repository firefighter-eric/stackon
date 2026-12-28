import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { init, view, play, peek, shuffle } from "../apps/chips/src/engine.ts";
import {
  start,
  initial,
  player,
  updateRoster,
  move,
  rewind,
  afterHand,
  finish,
  voidAndFinish,
  tableRecord,
  newTable,
  ranks,
} from "../apps/chips/src/game.ts";
await init(await readFile("apps/chips/public/stackon.wasm"));
const sum = (xs) => xs.reduce((a, b) => a + b, 0);
const hand = (stacks, button = 0, deck = null) => ({
  stacks,
  button,
  deck,
  small: 5,
  big: 10,
  actions: [],
});
const call = (seat) => ({ type: "call", seat });
const raise = (seat, to) => ({ type: "raise", seat, to });
const fold = (seat) => ({ type: "fold", seat });
const deal = { type: "deal" };
const pay = (...picks) => ({ type: "pay", picks });

test("the ten guide examples match all nine ranks in the Rust evaluator", async () => {
  const examples = JSON.parse(
    await readFile("apps/chips/hand-rankings.json", "utf8"),
  );
  assert.deepEqual(
    examples.map((item) => item.rank),
    [8, ...ranks.map((_, i) => i).reverse()],
  );
  assert.deepEqual(
    examples.filter((item) => item.royal).map((item) => item.cards),
    [[12, 11, 10, 9, 8]],
  );
  assert.notEqual(
    Math.max(...examples[1].cards.map((value) => value % 13)),
    12,
  );
  for (const { rank, cards } of examples) {
    assert.equal(cards.length, 5);
    assert.equal(new Set(cards).size, 5);
    // Put the illustrated hand on the board. 2♠ and 4♥ do not improve
    // any of these examples. The other player and burn cards use the rest.
    const deck = Array(52);
    const fixed = [0, 2, 5, 6, 7, 9, 11];
    [0, 15, ...cards].forEach((card, i) => {
      deck[fixed[i]] = card;
    });
    const unused = Array.from({ length: 52 }, (_, i) => i).filter(
      (i) => !deck.includes(i),
    );
    for (let i = 0; i < 52; i++) deck[i] ??= unused.shift();
    let h = hand([50, 50], 0, deck);
    for (const a of [raise(0, 50), call(1), { type: "show" }]) h = play(h, a);
    assert.deepEqual(view(h).board, cards);
    assert.equal(view(h).ranks[0], rank, ranks[rank]);
  }
});

test("a new table preserves closed results, public cards and no deck or private actions", () => {
  const base = initial();
  let s = start(base, {
    ...base.config,
    digital: true,
    players: base.config.players.slice(0, 2),
  });
  assert.throws(() => tableRecord(s));
  assert.throws(() => newTable(s));
  s = move(move(s, raise(0, 1000)), call(1));
  assert.ok(s.events.some((line) => line.startsWith("公共牌 · ")));
  assert.ok(!s.events.some((line) => line.startsWith("摊牌")));
  s = move(s, { type: "show" });
  s = move(s, pay(...view(s.hand).winners));
  assert.throws(() => voidAndFinish(s));
  const closed = finish(s, view(s.hand));
  const record = tableRecord(closed);
  const next = newTable(closed);
  assert.equal(record.num, 1);
  assert.ok(record.endedAt);
  assert.ok(record.history.some((line) => line.startsWith("摊牌 · 玩家 1 ")));
  assert.deepEqual(
    record.config.players.map((p) => p.balance),
    view(s.hand).players.map((p) => p.stack),
  );
  assert.doesNotMatch(
    JSON.stringify(record),
    /"(deck|hand|actions|shown|peek)":/,
  );
  assert.equal(next.num, 0);
  assert.deepEqual(next.history, []);
  assert.deepEqual(
    next.config.players.map((p) => p.balance),
    [1000, 1000],
  );
  assert.deepEqual(
    tableRecord({ ...closed, endedAt: undefined }).history,
    record.history,
  );
});

test("an all-in blind records the auto-dealt board once without requiring a bet", () => {
  const base = initial();
  const players = base.config.players.slice(0, 2);
  players[1] = { ...players[1], balance: 3, buy: 3 };
  const config = { ...base.config, players };
  const physical = start(base, config);
  const publicBoards = (lines) =>
    lines.filter((line) => line.startsWith("公共牌 · "));
  assert.deepEqual(publicBoards(physical.events), []);
  let s = start(base, { ...config, digital: true });
  assert.equal(view(s.hand).phase, "reveal");
  assert.equal(view(s.hand).board.length, 5);
  const board = publicBoards(s.events);
  assert.equal(board.length, 1);
  assert.equal(board[0].split(" ").length, 7);
  s = move(s, { type: "show" });
  s = move(s, pay(...view(s.hand).winners));
  assert.deepEqual(
    publicBoards(tableRecord(finish(s, view(s.hand))).history),
    board,
  );
});

test("voided last hand refunds blinds without changing completed hands or balances", () => {
  const base = initial();
  const s = start(base, {
    ...base.config,
    players: base.config.players.slice(0, 2),
  });
  const paid = move(move(s, fold(0)), pay([1]));
  const second = start(paid, afterHand(paid, view(paid.hand)));
  const record = tableRecord(voidAndFinish(second));
  assert.equal(record.num, 1);
  assert.deepEqual(
    record.config.players.map((p) => p.balance),
    [995, 1005],
  );
  assert.ok(record.history.some((line) => line.includes("收池")));
  assert.equal(record.history.at(-1), "本手作废，退回全部投入");
});

test("heads up: BB option, postflop order and a street boundary", () => {
  let h = hand([500, 500]);
  assert.equal(view(h).turn.seat, 0);
  assert.throws(() => view(play(h, call(1))));
  h = play(h, call(0));
  assert.equal(view(h).turn.call, 0);
  assert.equal(view(h).turn.seat, 1);
  h = play(h, call(1));
  assert.equal(view(h).phase, "deal");
  h = play(h, deal);
  assert.equal(view(h).turn.seat, 1);
  assert.equal(view(h).turn.min, 10);
  h = play(h, raise(1, 20));
  assert.equal(view(h).turn.call, 20);
  assert.equal(view(h).players[1].paid, 30);
  assert.throws(() => view(play(h, raise(0, 39))));
});

test("short all in: unacted players can raise, original raiser cannot until cumulative threshold", () => {
  let h = hand([1000, 38, 1000]);
  h = play(play(h, raise(0, 30)), raise(1, 38));
  assert.equal(view(h).turn.min, 58);
  assert.equal(view(h).turn.block, null);
  h = play(h, call(2));
  assert.equal(view(h).turn.call, 8);
  assert.ok(view(h).turn.block);
  assert.throws(() => view(play(h, raise(0, 1000))));
  let k = hand([38, 50, 900, 900]);
  for (const act of [raise(3, 30), raise(0, 38), raise(1, 50), call(2)])
    k = play(k, act);
  assert.equal(view(k).turn.seat, 3);
  assert.equal(view(k).turn.block, null);
  assert.equal(view(k).turn.min, 70);
});
test("three way runout, side pot eligibility and refund", () => {
  let h = hand([400, 100, 250]);
  for (const a of [raise(0, 400), call(1), call(2), deal]) h = play(h, a);
  assert.deepEqual(view(h).pots, {
    refunds: [150, 0, 0],
    pots: [
      { amount: 300, eligible: [0, 1, 2] },
      { amount: 300, eligible: [0, 2] },
    ],
  });
  assert.throws(() => view(play(h, pay([1], [1]))));
  h = play(h, pay([1], [2]));
  assert.deepEqual(
    view(h).players.map((p) => p.stack),
    [150, 300, 300],
  );
  assert.throws(() => view(play(h, pay([1], [2]))));
});
test("short blind, nobody left to act, no extra betting", () => {
  let h = hand([100, 3]);
  assert.equal(view(h).phase, "deal");
  assert.deepEqual(view(play(h, deal)).pots.refunds, [2, 0]);
  h = hand([100, 7]);
  assert.equal(view(h).turn.call, 2);
  assert.ok(view(h).turn.block);
  h = hand([500, 500, 4]);
  assert.equal(view(h).turn.call, 10);
  assert.equal(view(play(h, fold(0))).phase, "deal");
});

test("private cards, forced board tie, no re-deal, no forged winners", () => {
  const cards = Array.from({ length: 52 }, (_, i) => i);
  for (const [i, id] of [
    [5, 8],
    [6, 9],
    [7, 10],
    [9, 11],
    [11, 12],
  ]) {
    const j = cards.indexOf(id);
    [cards[i], cards[j]] = [cards[j], cards[i]];
  }
  const h = hand([200, 200], 0, cards);
  assert.deepEqual(peek(h, 0), [0, 2]);
  assert.deepEqual(view(h).shown, [null, null]);
  assert.throws(() => peek(play(h, fold(0)), 0));
  assert.throws(() => view({ ...h, deck: cards.fill(1, 0, 0).slice(1) }));
  const reveal = play(play(h, raise(0, 200)), call(1));
  assert.equal(view(reveal).phase, "reveal");
  assert.deepEqual(view(reveal).board, [8, 9, 10, 11, 12]);
  const s = play(reveal, { type: "show" });
  assert.deepEqual(view(s).winners, [[0, 1]]);
  assert.throws(() => view(play(s, pay([1]))));
  assert.deepEqual(view(play(s, pay([0, 1]))).awards, [200, 200]);
  for (let i = 0; i < 50; i++) assert.equal(new Set(shuffle()).size, 52);
});
test("seat swaps keep the dealer on the chosen player when the hand starts", () => {
  const s = initial();
  const [dealer, b, c, d] = s.config.players;
  for (const order of [
    [b, dealer, c, d],
    [d, b, c, dealer],
    [dealer, c, b, d],
  ]) {
    const { draft } = updateRoster(s.config, order, {});
    const { hand } = start(s, draft);
    assert.equal(draft.players[hand.button].id, dealer.id);
    assert.equal(view(hand).sb, (hand.button + 1) % order.length);
  }
});
test("removing a temporary seat cancels its pending rebuy before ID reuse", () => {
  const { config } = initial();
  const id = config.players.length;
  const { draft } = updateRoster(
    config,
    [...config.players, player(id, 1000)],
    {},
  );
  const removed = updateRoster(draft, config.players, { 1: 200, [id]: 500 });
  assert.deepEqual(removed.added, { 1: 200 });
  const replacement = updateRoster(
    removed.draft,
    [...removed.draft.players, player(id, 1000)],
    removed.added,
  );
  assert.equal(replacement.added[id], undefined);
  assert.equal(replacement.added[1], 200);
});
test("session rewind preserves stack, locks exposed cards, moves button and skips paused player", () => {
  const b = initial();
  b.config.players[1].paused = true;
  const s = start(b, b.config);
  const next = move(s, call(0));
  assert.deepEqual(view(rewind(next).hand), view(s.hand));
  const dealReady = move(move(next, call(2)), call(3));
  const flop = move(dealReady, deal);
  assert.throws(() => rewind(flop));
  assert.equal(view(flop.hand).turn.seat, 2);
  const beforePay = move(move(s, fold(0)), fold(2));
  const paid = move(beforePay, pay([3]));
  assert.deepEqual(rewind(paid).hand, beforePay.hand);
  const v = view(paid.hand);
  assert.equal(afterHand(paid, v).button, 2);
  assert.equal(afterHand(paid, v).players[1].balance, 1000);
  assert.equal(finish(paid, v).hand, null);
});
test("deterministic stress: digital and physical tables agree and conserve chips", () => {
  let seed = 9987;
  const rand = (n) => {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
    return Math.floor((seed * n) / 4294967296);
  };
  const deck = Array.from({ length: 52 }, (_, i) => i);
  for (let k = 0; k < 2000; k++) {
    const n = rand(5) + 2,
      stacks = Array.from({ length: n }, () => 1 + rand(2000));
    let a = hand(stacks, rand(n)),
      b = { ...a, deck };
    for (let i = 0; i < 180; i++) {
      let v = view(a),
        w = view(b);
      if (v.phase === "deal") {
        a = play(a, deal);
        v = view(a);
      }
      if (w.phase === "reveal") {
        b = play(b, { type: "show" });
        w = view(b);
      }
      assert.deepEqual(v.players, w.players);
      assert.deepEqual(v.turn, w.turn);
      assert.equal(v.phase, w.phase);
      if (v.phase === "settle") {
        assert.deepEqual(v.pots, w.pots);
        const end = play(a, pay(...w.winners)),
          d = play(b, pay(...w.winners));
        assert.deepEqual(view(end).players, view(d).players);
        assert.equal(sum(view(end).players.map((p) => p.stack)), sum(stacks));
        break;
      }
      const { seat, call: due, min, max, block } = v.turn;
      const action =
        due && rand(7) === 0
          ? fold(seat)
          : !block && rand(4) === 0
            ? raise(seat, rand(5) === 0 ? max : Math.min(max, min + rand(25)))
            : call(seat);
      a = play(a, action);
      b = play(b, action);
      assert.ok(i < 179, "must terminate");
    }
  }
});
