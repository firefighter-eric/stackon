import { previewSound } from "./audio.ts";
import { useState } from "react";
import {
  ArrowDown,
  ArrowUp,
  ChevronRight,
  RotateCw,
  UserPlus,
  UserMinus,
  Volume2,
  VolumeX,
} from "lucide-react";
import { Frame, NumberField } from "./common.tsx";
import {
  fmt,
  player,
  updateRoster,
  validate,
  type Settings,
  type Player,
} from "./game.ts";

export function resize(config: Settings, n: number) {
  const players = config.players.slice(0, n);
  while (players.length < n) {
    const fresh = player(
      players.length,
      config.start,
      Math.max(-1, ...players.map((p) => p.id)) + 1,
    );
    while (players.some((p) => p.name === fresh.name)) fresh.name += "号";
    players.push(fresh);
  }
  return { ...config, players, button: config.button < n ? config.button : 0 };
}
export function Setup({
  c,
  update,
  settings,
  begin,
}: {
  c: Settings;
  update: (c: Settings) => void;
  settings: () => void;
  begin: () => void;
}) {
  return (
    <section className="setup" aria-label="开桌">
      <img
        className="logo"
        alt="Stackon"
        src="./art/logo.webp"
        draggable={false}
      />
      <div className="segments counts" aria-label="入座人数" role="group">
        {[2, 3, 4, 5, 6].map((n) => (
          <button
            key={n}
            aria-label={n + " 人"}
            aria-pressed={n === c.players.length}
            onClick={() => update(resize(c, n))}
          >
            {n}
          </button>
        ))}
      </div>
      <div className="segments modes" role="group" aria-label="发牌方式">
        <button
          aria-pressed={!c.digital}
          onClick={() => update({ ...c, digital: false })}
        >
          实体牌
        </button>
        <button
          aria-pressed={c.digital}
          onClick={() => update({ ...c, digital: true })}
        >
          电子牌
        </button>
      </div>
      <button className="stakes" onClick={settings}>
        盲注 {fmt(c.small)} / {fmt(c.big)}　 起始{" "}
        {c.players.some((p) => p.balance !== c.start) ? "自定" : fmt(c.start)}
        <ChevronRight />
      </button>
      <button className="start" onClick={begin}>
        开始游戏
      </button>
    </section>
  );
}

type EditorProps = {
  config: Settings;
  onClose: () => void;
  apply: (c: Settings, left: Player[]) => void;
  between?: boolean;
  left?: Player[];
  selected?: number;
};
export function Editor({
  config,
  onClose,
  apply,
  between = false,
  left = [],
  selected,
}: EditorProps) {
  const [draft, set] = useState(config);
  const [exited, setExited] = useState(left);
  const [added, top] = useState<Record<number, number>>({});
  const [idx, select] = useState(selected ?? 0);
  const players = draft.players;
  const p = players[idx];
  const change = (values: Partial<Settings>) => set({ ...draft, ...values });
  const edit = (values: Partial<Player>) =>
    change({
      players: players.map((s, i) => (i === idx ? { ...s, ...values } : s)),
    });
  function roster(order: Player[]) {
    const next = updateRoster(draft, order, added);
    set(next.draft);
    top(next.added);
  }
  function swap(direction: number) {
    const dest = (idx + direction + players.length) % players.length;
    const order = [...players];
    [order[dest], order[idx]] = [order[idx], order[dest]];
    roster(order);
    select(dest);
  }
  function join() {
    const all = [...players, ...exited];
    const id = Math.max(...all.map((s) => s.id)) + 1;
    const newPlayer = player(id, draft.start, id);
    roster([...players, newPlayer]);
    select(players.length);
  }
  function leave() {
    if (between && config.players.some((s) => s.id === p.id))
      setExited([...exited, p]);
    const order = players.filter((s) => s !== p);
    roster(order);
    select(Math.min(idx, order.length - 1));
  }
  const result = {
    ...draft,
    players: players.map((q) => ({
      ...q,
      balance: q.balance + (added[q.id] || 0),
      buy: q.buy + (added[q.id] || 0),
    })),
  };
  const issue =
    validate(result) ||
    (Object.values(added).some(
      (n) => n < 0 || n > 99999999 || !Number.isInteger(n),
    ) &&
      "请检查补码金额");
  return (
    <Frame
      title={between ? "下一手设置" : "牌桌设置"}
      onClose={onClose}
      kind="settings"
    >
      <div className="fields">
        <NumberField
          label="小盲"
          value={draft.small}
          onValue={(small) => change({ small })}
        />
        <NumberField
          label="大盲"
          value={draft.big}
          onValue={(big) => change({ big })}
        />
        <NumberField
          label={between ? "新玩家筹码" : "起始筹码"}
          value={draft.start}
          onValue={(start) =>
            change({
              start,
              players: between
                ? players
                : players.map((s) => ({ ...s, balance: start, buy: start })),
            })
          }
        />
      </div>
      <div className="options">
        <button
          className="ink"
          onClick={() => change({ around: !draft.around })}
        >
          {draft.around ? "三四人围坐" : "三四人对坐"}
        </button>
        <button
          className="ink"
          aria-pressed={draft.sound}
          onClick={() => {
            previewSound(!draft.sound);
            change({ sound: !draft.sound });
          }}
        >
          {draft.sound ? <Volume2 /> : <VolumeX />} 音效
          {draft.sound ? "开" : "关"}
        </button>
      </div>
      <div className="roster" role="group" aria-label="选择要修改的玩家">
        {players.map((s, i) => (
          <button
            key={s.id}
            className="ink"
            aria-pressed={idx === i}
            onClick={() => select(i)}
          >
            {!between && draft.button === i ? "Ⓓ " : ""}
            {s.name || i + 1}
            {s.paused ? " · 暂离" : ""}
          </button>
        ))}
        {players.length < 6 && (
          <button className="ink" aria-label="添加玩家" onClick={join}>
            <UserPlus />
          </button>
        )}
      </div>
      <div className="fields">
        <label>
          名字
          <input
            value={p.name}
            maxLength={10}
            onFocus={(e) => e.currentTarget.select()}
            onChange={(e) => edit({ name: e.currentTarget.value })}
          />
        </label>
        {between ? (
          <NumberField
            min={0}
            label={"补码 · 现有 " + fmt(p.balance)}
            value={added[p.id] || 0}
            onValue={(n) => top({ ...added, [p.id]: n })}
          />
        ) : (
          <NumberField
            label="个人筹码"
            value={p.balance}
            onValue={(balance) => edit({ balance, buy: balance })}
          />
        )}
      </div>
      <div className="options">
        {between ? (
          <button className="ink" onClick={() => edit({ paused: !p.paused })}>
            {p.paused ? "重新入座" : "暂停一手"}
          </button>
        ) : (
          <button
            className="ink"
            aria-pressed={idx === draft.button}
            onClick={() => change({ button: idx })}
          >
            设为庄家
          </button>
        )}
        <button
          className="ink"
          aria-label="逆时针换位"
          onClick={() => swap(-1)}
        >
          <ArrowUp />
        </button>
        <button className="ink" aria-label="顺时针换位" onClick={() => swap(1)}>
          <ArrowDown />
        </button>
        <button
          className="ink"
          aria-pressed={p.flipped}
          onClick={() => edit({ flipped: !p.flipped })}
        >
          <RotateCw />
          转向
        </button>
        <button
          className="ink"
          aria-label="移出玩家"
          disabled={players.length <= 2}
          onClick={leave}
        >
          <UserMinus />
        </button>
      </div>
      {between && exited.length > left.length && (
        <p>
          本次离桌：
          {exited
            .slice(left.length)
            .map((p) => p.name + " " + fmt(p.balance))
            .join("、")}
        </p>
      )}
      <p className={issue ? "warn" : ""}>
        {issue ||
          (between
            ? "补码和离桌将在下一手生效。"
            : "从下方座位顺时针排列。也可以回到桌面点铭牌选人。")}
      </p>
      <button
        className="game-btn amber wide"
        disabled={!!issue}
        onClick={() => apply(result, exited)}
      >
        {between ? "确认并开下一手" : "保存设置"}
      </button>
    </Frame>
  );
}

export function Help({ close }: { close: () => void }) {
  return (
    <Frame title="怎么玩" onClose={close}>
      <h3>把设备平放在桌子中间</h3>
      <p>
        选 2–6
        人，点座位铭牌改名、换位或指定庄家。三四人可以在设置中切换围坐与对坐，横屏空间更充裕。
      </p>
      <h3>实体牌 · 推荐</h3>
      <p>
        自己发纸牌。亮起的座位行动，跟注可以点一下或向中间推。点筹码堆选面额，数字表示本轮一共投到多少。每轮结束按提示发公共牌。
      </p>
      <h3>电子牌</h3>
      <p>
        挡住自己的牌背，按住看牌，松手盖回。同屏无法验证身份，只适合相互信任的玩家。摊牌确认后会公开所有未弃牌者的底牌。
      </p>
      <h3>分池与纠错</h3>
      <p>
        未跟注的超额会退回。实体牌按池点赢家，可多选平分。零头从庄家左侧起顺时针分配。点右上角撤销，已发新牌或已亮牌不能回退。左上角可查看流水。
      </p>
      <p>
        这是一张本地虚拟筹码桌。牌局只保存在当前浏览器，清除网站数据会丢失记录。
      </p>
    </Frame>
  );
}
