import { useState } from "react";
import { Minus, Plus } from "lucide-react";
import { Frame, Chips, Push, NumberField } from "./common.tsx";
import { fmt } from "./game.ts";
import type { Action, View } from "./engine.ts";

export function Bet({
  v,
  angle,
  close,
  act,
  name,
  onChip,
}: {
  v: View;
  angle: number;
  close: () => void;
  act: (action: Action) => void;
  name: string;
  onChip: () => void;
}) {
  const t = v.turn!;
  const old = v.players[t.seat].round;
  const low = Math.min(t.min, t.max);
  const [to, set] = useState(low);
  const [confirm, ask] = useState(false);
  const valid = Number.isSafeInteger(to) && to >= low && to <= t.max;
  const all = to === t.max;
  const verb = all ? "全下到" : v.high === 0 ? "下注" : "加到";
  const update = (n: number) => {
    ask(false);
    set(n);
  };
  function submit() {
    if (!valid) return;
    if (all && !confirm) {
      ask(true);
      return;
    }
    act({ type: "raise", seat: t.seat, to });
  }
  return (
    <Frame
      title={name + " · " + (v.high === 0 ? "下注" : "加注")}
      onClose={close}
      angle={angle}
      kind="bet"
    >
      <div className="bet-fields">
        <button
          className="round"
          aria-label="减一"
          disabled={to <= low}
          onClick={() => update(to - 1)}
        >
          <Minus />
        </button>
        <NumberField
          label="本轮目标"
          value={to}
          min={low}
          max={t.max}
          onValue={update}
        />
        <button
          className="round"
          aria-label="加一"
          disabled={to >= t.max}
          onClick={() => update(to + 1)}
        >
          <Plus />
        </button>
      </div>
      <input
        type="range"
        aria-label="调整目标"
        min={low}
        max={t.max}
        value={Math.min(t.max, Math.max(low, to))}
        onChange={(e) => update(Number(e.target.value))}
      />
      <div className="token-row">
        {[5, 10, 25, 100].map((val, i) => (
          <button
            key={val}
            disabled={to + val > t.max}
            aria-label={"再加 " + val}
            onClick={() => {
              update(to + val);
              onChip();
            }}
          >
            <Chips value={val} index={i} />
          </button>
        ))}
      </div>
      <div className="options">
        <button className="ink" onClick={() => update(low)}>
          最小 {fmt(low)}
        </button>
        <button className="ink" onClick={() => update(t.max)}>
          全下 {fmt(t.max)}
        </button>
      </div>
      <p className={!valid || confirm ? "warn" : ""}>
        {!valid
          ? "请填 " + fmt(low) + " 到 " + fmt(t.max) + " 之间的整数"
          : confirm
            ? "将投入全部剩余筹码，确认全下？"
            : `已投 ${fmt(old)} · 再投 ${fmt(to - old)} · 余 ${fmt(t.max - to)}`}
      </p>
      <Push
        angle={angle}
        className="game-btn amber wide"
        disabled={!valid}
        submit={submit}
      >
        {confirm ? "确认全下" : verb + " " + fmt(to)}
      </Push>
    </Frame>
  );
}
