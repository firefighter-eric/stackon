import { useEffect, useRef, useState } from "react";
import {
  Settings as Cog,
  Undo2,
  Volume2,
  VolumeX,
  BookOpen,
  ChevronRight,
} from "lucide-react";
import { commit } from "./storage.ts";
import { view, type Action } from "./engine.ts";
import {
  afterHand,
  finish,
  fmt,
  move,
  newTable,
  nextButton,
  rewind,
  start,
  type Settings,
  type Session,
  type Player,
} from "./game.ts";
import { Frame } from "./common.tsx";
import { Editor, Help, Setup } from "./Setup.tsx";
import { Seat, layout, Center, usePrivacy, useWide } from "./Seats.tsx";
import { Bet } from "./Bet.tsx";
import { Settlement, Summary, History } from "./Settlement.tsx";
import {
  actionSounds,
  playSound,
  prepareAudio,
  previewSound,
  stopAudio,
  type Cue,
} from "./audio.ts";

type Dialog =
  | "settings"
  | "menu"
  | "finish"
  | "reset"
  | "undo"
  | "confirm"
  | "bet"
  | "history"
  | "help"
  | "settle"
  | "between"
  | "leave";
export function App({ initial }: { initial: Session }) {
  const [s, set] = useState(initial);
  const [modal, open] = useState<Dialog | null>(null);
  const [error, fail] = useState("");
  const [action, plan] = useState<Action | null>(null);
  const [selected, select] = useState(0);
  const [steps, step] = useState(1);
  const [busy, wait] = useState(false);
  const gate = useRef(false);
  const saved = useRef(s.rev);
  const lockUntil = useRef(0);
  const [offline, setOffline] = useState(false);
  const privacy = usePrivacy();
  const c = s.config;
  const wide = useWide();
  const spots = layout(c, wide);
  const v = s.hand ? view(s.hand) : null;
  const t = v?.turn;
  const active = t ? t.seat : -1;
  const angle = t
    ? (spots[active].angle + (c.players[active].flipped ? 180 : 0)) % 360
    : 0;
  const setup = !s.closed && !s.hand;
  const ended = v?.phase === "complete";
  const next = ended ? afterHand(s, v) : null;
  const close = () => open(null);
  useEffect(() => {
    const hide = () => {
      if (document.hidden) stopAudio();
    };
    document.addEventListener("visibilitychange", hide);
    return () => {
      document.removeEventListener("visibilitychange", hide);
      stopAudio();
    };
  }, []);
  useEffect(() => {
    if (!import.meta.env.PROD || !("serviceWorker" in navigator)) return;
    let alive = true;
    navigator.serviceWorker.ready.then(() => {
      if (alive) setOffline(true);
    });
    return () => {
      alive = false;
    };
  }, []);
  function dialog(m: Dialog) {
    privacy.cover();
    open(m);
  }
  function config(config: Settings) {
    if (!gate.current) set({ ...s, config });
  }
  async function save(
    create: () => Session,
    after: Dialog | null = null,
    feedback?: Action | "begin" | "undo" | "call",
  ) {
    if (
      gate.current ||
      saved.current !== s.rev ||
      privacy.lock.current ||
      Date.now() < lockUntil.current
    )
      return;
    gate.current = true;
    wait(true);
    try {
      const data = create();
      const result = data.hand ? view(data.hand) : null;
      const cues: Cue[] =
        typeof feedback === "string"
          ? [feedback]
          : feedback && v && result
            ? actionSounds(feedback, v, result)
            : [];
      if (data.config.sound && cues.length) prepareAudio();
      const updated = await commit(data);
      saved.current = updated.rev;
      privacy.cover();
      set(updated);
      open(after);
      if (updated.config.sound) void playSound(cues);
      else stopAudio();
      if (
        feedback === "begin" ||
        (typeof feedback === "object" &&
          ["call", "raise", "pay"].includes(feedback.type))
      ) {
        lockUntil.current = Date.now() + 200;
      }
    } catch (e) {
      fail(e instanceof Error ? e.message : "无法保存，请重试");
    } finally {
      gate.current = false;
      wait(false);
    }
  }
  function act(a: Action) {
    void save(() => move(s, a), null, a);
  }
  function confirm(a: Action) {
    plan(a);
    dialog("confirm");
  }
  function edit(i: number) {
    select(i);
    dialog("settings");
  }
  function resume(config: Settings, exited: Player[]) {
    if (!v) return;
    const changes: string[] = [];
    for (const p of config.players) {
      const prev = c.players.find((q) => q.id === p.id);
      if (!prev) changes.push(p.name + " 入座 " + fmt(p.buy));
      else if (p.buy !== prev.buy)
        changes.push(p.name + " 补码 " + fmt(p.buy - prev.buy));
    }
    for (const p of exited.slice(s.left.length))
      changes.push(p.name + " 离桌 " + fmt(p.balance));
    void save(
      () =>
        start(
          { ...s, events: [...s.events, ...changes] },
          { ...config, button: nextButton(c, v.bb, config) },
          exited,
        ),
      null,
      "begin",
    );
  }
  function nextHand() {
    if (!next) return;
    if (next.players.filter((p) => !p.paused && p.balance > 0).length < 2)
      dialog("between");
    else resume(next, s.left);
  }
  const modalClose = () => {
    fail("");
    close();
  };
  const actionTitle =
    action?.type === "show"
      ? "公开底牌"
      : action?.type === "fold"
        ? "确认弃牌"
        : "确认全下";
  const content = () => {
    switch (modal) {
      case "settings":
        return (
          <Editor
            config={c}
            selected={selected}
            onClose={close}
            apply={(cfg) => {
              config(cfg);
              close();
            }}
          />
        );
      case "between":
        return (
          next && (
            <Editor
              config={next}
              left={s.left}
              between
              onClose={close}
              apply={resume}
            />
          )
        );
      case "help":
        return <Help close={close} />;
      case "bet":
        return (
          v &&
          t && (
            <Bet
              v={v}
              name={c.players[active].name}
              onChip={() => {
                if (c.sound) void playSound(["chip"]);
              }}
              angle={angle}
              act={act}
              close={close}
            />
          )
        );
      case "history":
        return <History s={s} v={v} close={close} />;
      case "settle":
        return v?.pots && <Settlement s={s} v={v} close={close} act={act} />;
      case "undo":
        return (
          <Frame title="撤销操作" onClose={close}>
            <p>选择要撤销到的那一步，之后的动作一并回退。</p>
            <div className="undo-list">
              {s.undo
                .slice()
                .reverse()
                .map((idx, i) => (
                  <button
                    className="ink"
                    aria-pressed={steps >= i + 1}
                    key={idx}
                    onClick={() => step(i + 1)}
                  >
                    {s.events[idx]}
                  </button>
                ))}
            </div>
            <button
              className="game-btn amber wide"
              onClick={() => save(() => rewind(s, steps), null, "undo")}
            >
              撤销 {steps} 步
            </button>
          </Frame>
        );
      case "confirm":
        return (
          action && (
            <Frame
              title={actionTitle}
              angle={action.type === "show" ? 0 : angle}
              onClose={close}
              kind="compact"
            >
              <p>
                {action.type === "show"
                  ? "即将公开所有未弃牌玩家的底牌，亮牌后不能回退。"
                  : c.players[active].name +
                    (action.type === "fold"
                      ? " 将放弃本手，投入的筹码留在底池。"
                      : " 将投入剩余的 " + fmt(t!.call) + " 筹码。")}
              </p>
              <div className="options">
                <button className="game-btn" onClick={close}>
                  取消
                </button>
                <button className="game-btn amber" onClick={() => act(action)}>
                  {actionTitle}
                </button>
              </div>
            </Frame>
          )
        );
      case "finish":
      case "leave":
      case "reset":
        return (
          <Frame
            title={
              modal === "finish"
                ? "结束本桌"
                : modal === "leave"
                  ? "作废本手并结束"
                  : "再开一桌"
            }
            onClose={close}
            kind="compact"
          >
            <p>
              {modal === "finish"
                ? "结算本桌所有玩家，之后无法撤销派彩。"
                : modal === "leave"
                  ? "将退回本手的所有投入并结束牌桌。已完成的手牌不受影响。"
                  : "当前桌结算和记录会清除，保留玩家名与桌面设置。"}
            </p>
            <div className="options">
              <button className="game-btn" onClick={close}>
                取消
              </button>
              <button
                className="game-btn ruby"
                onClick={() =>
                  save(() =>
                    modal === "finish"
                      ? finish(s, v!)
                      : modal === "reset"
                        ? newTable(s)
                        : {
                            ...s,
                            closed: true,
                            hand: null,
                            history: [
                              ...s.history,
                              ...s.events,
                              "本手作废，退回全部投入",
                            ],
                            events: [],
                            undo: [],
                            num: s.num - 1,
                          },
                  )
                }
              >
                确认
              </button>
            </div>
          </Frame>
        );
      case "menu":
        return (
          <Frame
            title={"第 " + s.num + " 手 · " + (c.digital ? "电子牌" : "实体牌")}
            onClose={close}
          >
            <div className="menu-list">
              {ended && (
                <button className="ink" onClick={() => dialog("between")}>
                  补码、换位与盲注 <ChevronRight />
                </button>
              )}
              <button className="ink" onClick={() => dialog("history")}>
                牌局记录 <ChevronRight />
              </button>
              <button className="ink" onClick={() => dialog("help")}>
                怎么玩 <BookOpen />
              </button>
              <button
                className="ink"
                onClick={() =>
                  save(
                    () => ({ ...s, config: { ...c, sound: !c.sound } }),
                    "menu",
                    "call",
                  )
                }
              >
                音效{c.sound ? "开" : "关"}{" "}
                {c.sound ? <Volume2 /> : <VolumeX />}
              </button>
              <button
                className="ink"
                disabled={!c.sound}
                onClick={() => previewSound(c.sound)}
              >
                试听筹码声 <Volume2 />
              </button>
              <button
                className="ink"
                onClick={() => dialog(ended ? "finish" : "leave")}
              >
                {ended ? "结束本桌" : "作废本手并结束"}
                <ChevronRight />
              </button>
            </div>
            <p>
              {offline ? "已缓存 · 可离线重开" : "本地自动保存"}
              　·　仅限虚拟筹码
            </p>
          </Frame>
        );
      default:
        return null;
    }
  };
  return (
    <div
      className={`table ${setup ? "opening" : "playing"} ${wide ? "wide-view" : "flat"} ${c.digital ? "digital" : ""} ${c.players.length >= 5 ? "many" : ""}`}
      aria-busy={busy}
      onPointerDownCapture={(e) => {
        if (privacy.lock.current) {
          e.preventDefault();
          e.stopPropagation();
          privacy.cover();
        }
      }}
    >
      <div className="line" />
      {!s.closed && (
        <>
          <button
            className="corner round left"
            aria-label={setup ? "牌桌设置" : "牌桌菜单"}
            onClick={() => (setup ? edit(0) : dialog("menu"))}
          >
            <Cog />
          </button>
          {setup ? (
            <button
              className="corner round right"
              aria-label="怎么玩"
              onClick={() => dialog("help")}
            >
              ?
            </button>
          ) : (
            <button
              className="corner round right"
              disabled={!s.undo.length}
              aria-label="撤销"
              onClick={() => {
                step(1);
                dialog("undo");
              }}
            >
              <Undo2 />
            </button>
          )}
          {spots.map((pos, i) => (
            <Seat
              key={c.players[i].id}
              {...{
                pos,
                i,
                c,
                v,
                hand: s.hand,
                edit: () => edit(i),
                act,
                confirm,
                raise: () => dialog("bet"),
                open: privacy.open,
                cover: privacy.cover,
                reveal: privacy.reveal,
              }}
            />
          ))}
          {setup ? (
            <Setup
              c={c}
              update={config}
              settings={() => edit(0)}
              begin={() => save(() => start(s, c), null, "begin")}
            />
          ) : (
            v && (
              <Center
                v={v}
                c={c}
                num={s.num}
                act={act}
                confirm={confirm}
                settle={() => dialog("settle")}
                next={nextHand}
              />
            )
          )}
          {ended && (
            <button className="manage ink" onClick={() => dialog("between")}>
              补码 / 换位
            </button>
          )}
        </>
      )}
      {s.closed && (
        <Summary
          s={s}
          history={() => dialog("history")}
          reset={() => dialog("reset")}
        />
      )}
      {busy && <div className="saving" />}
      {error ? (
        <Frame title="操作未完成" onClose={modalClose}>
          <p role="alert">{error}</p>
          <button className="game-btn" onClick={() => location.reload()}>
            刷新牌桌
          </button>
        </Frame>
      ) : (
        content()
      )}
    </div>
  );
}
