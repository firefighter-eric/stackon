import {
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
} from "react";
import { Eye, EyeOff } from "lucide-react";
import { peek, type View, type Hand, type Action } from "./engine.ts";
import { fmt, streets, type Settings } from "./game.ts";
import { Card, Push } from "./common.tsx";

export type Spot = {
  angle: number;
  x: number;
  y: number;
  side: boolean;
  columns: number;
};
export function layout(c: Settings, wide: boolean): Spot[] {
  const n = c.players.length;
  const across = wide && c.around && (n === 3 || n === 4);
  const bottom = Math.floor(n / 2);
  return c.players.map((p, i) => {
    let angle = 0,
      x = 50,
      y = 100;
    let columns = 1;
    if (across) {
      if (i === 1) {
        angle = 90;
        x = 0;
        y = 50;
      } else if (i === n - 1) {
        angle = 270;
        x = 100;
        y = 50;
      } else if (i === 2) {
        angle = 180;
        y = 0;
      }
    } else {
      const up = i >= bottom;
      columns = up ? n - bottom : bottom;
      x =
        50 +
        ((up ? i - bottom : bottom - 1 - i) - (columns - 1) / 2) *
          (91 / columns);
      y = up ? 0 : 100;
      angle = up ? 180 : 0;
    }
    return { angle, x, y, side: angle % 180 !== 0, columns, flip: p.flipped };
  });
}
export function useWide() {
  const query =
    "(min-width: 740px) and (min-height: 500px) and (min-aspect-ratio: 11/10)";
  const [wide, setWide] = useState(() => matchMedia(query).matches);
  useEffect(() => {
    const m = matchMedia(query);
    const resize = () => setWide(m.matches);
    m.addEventListener("change", resize);
    return () => m.removeEventListener("change", resize);
  }, []);
  return wide;
}

type SeatProps = {
  i: number;
  pos: Spot;
  c: Settings;
  v: View | null;
  hand: Hand | null;
  edit: () => void;
  act: (a: Action) => void;
  raise: () => void;
  confirm: (action: Action) => void;
  open: number | null;
  cover: () => void;
  reveal: (seat: number) => void;
};
export function Seat({
  i,
  pos,
  c,
  v,
  hand,
  edit,
  act,
  raise,
  confirm,
  open,
  cover,
  reveal,
}: SeatProps) {
  const p = c.players[i],
    current = v?.players[i],
    t = v?.turn;
  const playing = !!current;
  const active = t?.seat === i;
  const dealer = i === c.button;
  const pause = p.paused || p.balance === 0;
  const stack = !current || pause ? p.balance : current.stack;
  const css = {
    left: pos.x + "%",
    top: pos.y + "%",
    transform: `translate(-50%,-100%) rotate(${pos.angle}deg)`,
    "--cols": pos.columns,
  } as CSSProperties;
  const all = current && current.stack === 0;
  const status = pause
    ? "暂离"
    : !current
      ? ""
      : !current.live
        ? "弃牌"
        : v?.phase === "complete"
          ? v.awards[i]
            ? "收池 " + fmt(v.awards[i])
            : ""
          : all
            ? "全下"
            : i === v?.sb
              ? "小盲"
              : i === v?.bb
                ? "大盲"
                : "";
  const canPeek =
    hand?.deck &&
    current?.live &&
    (v?.phase === "betting" || v?.phase === "reveal");
  const raiseAllowed = active && !t.block;
  const allCall = active && t.call > 0 && t.call === stack;
  const allRaise = active && t.max <= t.min;
  const push = () => {
    if (!active || open !== null) return;
    const action = { type: "call", seat: i } as const;
    if (allCall) confirm(action);
    else act(action);
  };
  const info = (
    <>
      <span className="identity">
        <span>{p.name}</span>
        <b>{fmt(stack)}</b>
      </span>
      {dealer && (
        <span className="dealer" aria-label="庄家">
          D
        </span>
      )}
    </>
  );
  return (
    <section
      className={`seat ${pos.side ? "side" : ""} ${active ? "active" : ""} ${pause || (current && !current.live) ? "folded" : ""} ${pos.columns === 3 ? "third" : ""}`}
      style={css}
      aria-label={p.name}
    >
      <div className={"facing" + (p.flipped ? " flipped" : "")}>
        {current && v?.phase !== "complete" && !pause && (
          <div className="contribution">
            {current.round > 0 && (
              <>
                <img
                  draggable={false}
                  src={`./art/chip-${i % 4}.webp`}
                  alt=""
                />
                {fmt(current.round)}
              </>
            )}
            {status && <span>{status}</span>}
            {current.live && current.acted === 0 && current.round === 0 && (
              <span>过牌</span>
            )}
          </div>
        )}
        {v?.phase === "complete" && status && (
          <div className="contribution">{status}</div>
        )}
        <div className="supplies">
          {stack > 0 &&
            !pause &&
            (raiseAllowed ? (
              <button
                className="rack"
                onClick={raise}
                aria-label={p.name + " 选筹码"}
              >
                <img src="./art/rack.webp" alt="" draggable={false} />
              </button>
            ) : (
              <img
                className="rack"
                src="./art/rack.webp"
                alt=""
                draggable={false}
              />
            ))}
          {canPeek && (
            <PrivateCards
              hand={hand}
              seat={i}
              name={p.name}
              visible={open === i}
              reveal={() => reveal(i)}
              cover={cover}
            />
          )}
          {v?.shown[i] && (
            <div className="mini-hand">
              {v.shown[i]!.map((card) => (
                <Card value={card} key={card} />
              ))}
            </div>
          )}
        </div>
        {playing ? (
          <div className="plaque">{info}</div>
        ) : (
          <button
            className="plaque"
            aria-label={"设置" + p.name}
            onClick={edit}
          >
            {info}
          </button>
        )}
        {active && (
          <div className="actions">
            <button
              className="game-btn ruby"
              disabled={!t.call}
              onClick={() => confirm({ type: "fold", seat: i })}
            >
              弃牌
            </button>
            <Push angle={pos.angle} className="game-btn call" submit={push}>
              {t.call ? (allCall ? "全下跟 " : "跟 ") + fmt(t.call) : "过牌"}
            </Push>
            <button
              className="game-btn amber"
              disabled={!raiseAllowed}
              onClick={raise}
            >
              {allRaise && raiseAllowed ? "全下" : v?.high ? "加注" : "下注"}
            </button>
          </div>
        )}
        {active && t.block && <span className="blocked">{t.block}</span>}
        {active && pos.side && v && (
          <span className="side-pot">底池 {fmt(total(v))}</span>
        )}
      </div>
      {active && (
        <span className="sr" aria-live="polite">
          轮到{p.name}，{t.call ? "需跟" + t.call : "可以过牌"}，
          {t.block ?? "最少加到" + Math.min(t.min, t.max)}
        </span>
      )}
      {open !== null && (
        <button
          aria-label="全部盖牌"
          className="emergency"
          onPointerDown={cover}
          onClick={cover}
        >
          <EyeOff />
          盖牌
        </button>
      )}
    </section>
  );
}
function PrivateCards({
  hand,
  seat,
  name,
  visible,
  reveal,
  cover,
}: {
  hand: Hand;
  seat: number;
  name: string;
  visible: boolean;
  reveal: () => void;
  cover: () => void;
}) {
  const button = useRef<HTMLButtonElement>(null);
  const cards = visible ? peek(hand, seat) : [];
  return (
    <button
      className={"look" + (visible ? " visible" : "")}
      ref={button}
      aria-label={name + " 按住看牌"}
      onContextMenu={(e) => e.preventDefault()}
      onPointerDown={(e) => {
        if (e.button !== 0 || !e.isPrimary) return;
        e.preventDefault();
        e.currentTarget.setPointerCapture(e.pointerId);
        reveal();
      }}
      onPointerMove={(e) => {
        if (!visible) return;
        const r = e.currentTarget.getBoundingClientRect();
        if (
          e.clientX < r.left ||
          e.clientX > r.right ||
          e.clientY < r.top ||
          e.clientY > r.bottom
        )
          cover();
      }}
      onKeyDown={(e) => {
        if (e.code === "Space" || e.code === "Enter") {
          e.preventDefault();
          if (!e.repeat) reveal();
        }
      }}
      onPointerCancel={cover}
      onPointerUp={cover}
      onLostPointerCapture={cover}
      onPointerLeave={cover}
      onKeyUp={cover}
      onBlur={cover}
    >
      {visible ? (
        cards.map((card) => <Card key={card} value={card} />)
      ) : (
        <>
          <i />
          <i />
          <span>
            <Eye />
            按住看
          </span>
        </>
      )}
    </button>
  );
}
export function usePrivacy() {
  const [open, setOpen] = useState<number | null>(null);
  const lock = useRef(false);
  function cover() {
    lock.current = false;
    setOpen(null);
  }
  function reveal(i: number) {
    if (!lock.current) {
      lock.current = true;
      setOpen(i);
    }
  }
  useLayoutEffect(() => {
    const hide = (e: Event) => {
      if (e instanceof KeyboardEvent && e.key !== "Escape") return;
      document.body.classList.add("covered");
      cover();
    };
    for (const evt of [
      "blur",
      "resize",
      "orientationchange",
      "pagehide",
      "pointercancel",
      "pointerup",
      "keydown",
    ])
      window.addEventListener(evt, hide);
    document.addEventListener("visibilitychange", hide);
    return () => {
      for (const evt of [
        "blur",
        "resize",
        "orientationchange",
        "pagehide",
        "pointercancel",
        "pointerup",
        "keydown",
      ])
        window.removeEventListener(evt, hide);
      document.removeEventListener("visibilitychange", hide);
    };
  }, []);
  useLayoutEffect(() => {
    if (open !== null) document.body.classList.remove("covered");
  }, [open]);
  return { open, cover, reveal, lock };
}
export const total = (v: View) => v.players.reduce((sum, p) => sum + p.paid, 0);
export function Center({
  v,
  c,
  num,
  act,
  confirm,
  settle,
  next,
}: {
  v: View;
  c: Settings;
  num: number;
  act: (a: Action) => void;
  confirm: (a: Action) => void;
  settle: () => void;
  next: () => void;
}) {
  const amount = total(v);
  const end = v.phase === "complete";
  const kept = amount - (v.pots?.refunds.reduce((s, v) => s + v, 0) ?? 0);
  const label = end ? "已派彩" : "底池";
  const pot = (
    <span>
      <small>{label}</small> <strong>{fmt(end ? kept : amount)}</strong>
    </span>
  );
  const info = (
    <>
      第 {num} 手 <em aria-hidden="true">♦</em>
      <span>{streets[v.street]}</span>
      <em aria-hidden="true">♦</em> 盲注 {fmt(c.small)} / {fmt(c.big)}
    </>
  );
  return (
    <main className={"center " + (v.board.length ? "with-board" : "")}>
      <div className="round-info reverse" aria-hidden="true">
        {info}
      </div>
      <div className="middle">
        <div className="reverse" aria-hidden="true">
          {pot}
        </div>
        <img
          className="pot"
          key={amount}
          src="./art/pot.webp"
          alt=""
          draggable={false}
        />
        <div>{pot}</div>
      </div>
      {v.board.length > 0 && (
        <div className="board">
          {v.board.map((card) => (
            <Card value={card} key={card} />
          ))}
        </div>
      )}
      <div className="round-info">{info}</div>
      {v.phase === "deal" && (
        <div className="prompt">
          <span>
            {v.runout
              ? "请补齐公共牌"
              : `请发${streets[v.street + 1]} ${v.street === 0 ? 3 : 1} 张`}
          </span>
          <button
            className="game-btn amber"
            onClick={() => act({ type: "deal" })}
          >
            已发牌
          </button>
        </div>
      )}
      {v.phase === "reveal" && (
        <button
          className="game-btn amber"
          onClick={() => confirm({ type: "show" })}
        >
          摊牌比牌
        </button>
      )}
      {v.phase === "settle" && (
        <button className="game-btn amber" onClick={settle}>
          {v.winners.length ? "确认派彩" : "选择赢家"}
        </button>
      )}
      {end && (
        <div className="prompt">
          <button className="game-btn" onClick={settle}>
            结算明细
          </button>
          <button className="game-btn amber" onClick={next}>
            下一手
          </button>
        </div>
      )}
    </main>
  );
}
