import { useState } from "react";
import { Frame, Card } from "./common.tsx";
import { fmt, ranks, type Session } from "./game.ts";
import { view, play, type View, type Action } from "./engine.ts";
export function Settlement({
  s,
  v,
  close,
  act,
}: {
  s: Session;
  v: View;
  close: () => void;
  act: (action: Action) => void;
}) {
  const { pots, refunds } = v.pots!;
  const players = s.config.players;
  const [picks, set] = useState(() =>
    v.winners.length
      ? v.winners
      : pots.map((p) => (p.eligible.length === 1 ? p.eligible : [])),
  );
  const done = v.phase === "complete";
  const ready = picks.every((ids) => ids.length);
  const result = done
    ? v
    : ready
      ? view(play(s.hand!, { type: "pay", picks }))
      : null;
  function toggle(i: number, id: number) {
    set(
      picks.map((ids, k) =>
        k !== i
          ? ids
          : ids.includes(id)
            ? ids.filter((j) => j !== id)
            : [...ids, id],
      ),
    );
  }
  return (
    <Frame
      title={done ? "结算明细" : v.winners.length ? "派彩确认" : "选择赢家"}
      onClose={close}
      kind="settlement"
    >
      {v.shown.some(Boolean) && (
        <>
          <div className="board">
            {v.board.map((card) => (
              <Card key={card} value={card} />
            ))}
          </div>
          {v.shown.map(
            (pair, i) =>
              pair && (
                <div className="result-row" key={i}>
                  <b>{players[i].name}</b>
                  <div>
                    {pair.map((card) => (
                      <Card key={card} value={card} />
                    ))}
                  </div>
                  <span>{ranks[v.ranks[i]!]}</span>
                </div>
              ),
          )}
        </>
      )}
      {refunds.map(
        (refund, i) =>
          refund > 0 && (
            <p key={i}>
              未跟注 · 退回 {players[i].name} {fmt(refund)}
            </p>
          ),
      )}
      {!v.winners.length && (
        <p>按池点选赢家，多选即平分。零头从庄家左侧开始分配。</p>
      )}
      {pots.map((pot, i) => (
        <section className="pot-row" key={i}>
          <h3>
            {i === 0 ? "主池" : "边池 " + i}　{fmt(pot.amount)}
          </h3>
          <div className="options">
            {pot.eligible.map((id) => (
              <button
                key={id}
                className="ink"
                disabled={!!v.winners.length || pot.eligible.length === 1}
                aria-pressed={picks[i].includes(id)}
                onClick={() => toggle(i, id)}
              >
                {picks[i].includes(id) ? "✓ " : ""}
                {players[id].name}
              </button>
            ))}
          </div>
        </section>
      ))}
      {result && (
        <table>
          <thead>
            <tr>
              <th>玩家</th>
              <th>收池</th>
              <th>结算后</th>
            </tr>
          </thead>
          <tbody>
            {result.players.map(
              (p, i) =>
                !!s.hand!.stacks[i] && (
                  <tr key={i}>
                    <td>{players[i].name}</td>
                    <td>{fmt(result.awards[i])}</td>
                    <td>{fmt(p.stack)}</td>
                  </tr>
                ),
            )}
          </tbody>
        </table>
      )}
      {done ? (
        <button className="game-btn wide" onClick={close}>
          回到桌面
        </button>
      ) : (
        <button
          disabled={!ready}
          className="game-btn amber wide"
          onClick={() => act({ type: "pay", picks })}
        >
          确认派彩
        </button>
      )}
    </Frame>
  );
}
export function Ledger({ s, v }: { s: Session; v?: View | null }) {
  const all = [...s.config.players, ...s.left];
  return (
    <table>
      <thead>
        <tr>
          <th>玩家</th>
          <th>累计入桌</th>
          <th>余额</th>
          <th>净变化</th>
        </tr>
      </thead>
      <tbody>
        {all.map((p, i) => {
          const balance =
            v?.players[i] && !p.paused ? v.players[i].stack : p.balance;
          const delta = balance - p.buy;
          return (
            <tr key={p.id}>
              <td>
                {p.name}
                {i >= s.config.players.length ? " · 离桌" : ""}
              </td>
              <td>{fmt(p.buy)}</td>
              <td>{fmt(balance)}</td>
              <td className={delta > 0 ? "positive" : ""}>
                {delta > 0 ? "+" : ""}
                {fmt(delta)}
              </td>
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}
export function Summary({
  s,
  reset,
  history,
}: {
  s: Session;
  reset: () => void;
  history: () => void;
}) {
  return (
    <section className="panel summary">
      <h2>本桌结算 · {s.num} 手</h2>
      <Ledger s={s} />
      <div className="options">
        <button className="game-btn" onClick={history}>
          牌局记录
        </button>
        <button className="game-btn amber" onClick={reset}>
          再开一桌
        </button>
      </div>
    </section>
  );
}
export function History({
  s,
  v,
  close,
}: {
  s: Session;
  v: View | null;
  close: () => void;
}) {
  const lines = [...s.history, ...s.events];
  return (
    <Frame title="牌局记录" onClose={close}>
      {!s.closed && <Ledger s={s} v={v} />}
      <ol className="history">
        {lines.reverse().map((line, i) => (
          <li key={i}>{line}</li>
        ))}
      </ol>
    </Frame>
  );
}
