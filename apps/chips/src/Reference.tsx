import { useEffect, useState } from "react";
import { ChevronRight } from "lucide-react";
import { Card, Frame } from "./common.tsx";
import { fmt, ranks, type Session, type TableRecord } from "./game.ts";
import type { View } from "./engine.ts";
import { archives } from "./storage.ts";
import { Instructions } from "./Setup.tsx";
import { Ledger } from "./Settlement.tsx";
import examples from "../hand-rankings.json";

const hands = examples.map(({ rank, royal, cards, rule }) => ({
  name: royal ? "皇家同花顺" : ranks[rank],
  cards,
  rule,
}));

function Rankings() {
  return (
    <ol className="rankings" aria-label="牌型从大到小">
      {hands.map(({ name, cards }, i) => (
        <li key={name}>
          <span>{String(i + 1).padStart(2, "0")}</span>
          <b>{name}</b>
          <div className="examples">
            {cards.map((value) => (
              <Card key={value} value={value} illustrated />
            ))}
          </div>
        </li>
      ))}
    </ol>
  );
}

function ComparisonRules() {
  return (
    <>
      <h3>怎么比牌</h3>
      <p>
        从两张底牌和五张公共牌中选最强的五张。可以只用公共牌。花色不分大小，最佳五张相同就平分共同赢得的底池。
      </p>
      {hands.map(({ name, rule }) => (
        <p key={name}>
          <b>{name}</b>　{rule}
        </p>
      ))}
      <p>
        顺子里 A 可大可小。10 J Q K A 最大，A 2 3 4 5 最小，不能跨过 A
        连成顺子。
      </p>
    </>
  );
}

function HandLog({ entries }: { entries: string[] }) {
  const hands: { title: string; lines: string[] }[] = [];
  for (const line of entries) {
    if (/^第 \d+ 手 · 庄家 /.test(line)) {
      hands.push({ title: line, lines: [] });
    } else {
      if (!hands.length) hands.push({ title: "开桌", lines: [] });
      hands[hands.length - 1].lines.push(line);
    }
  }
  return hands.reverse().map(({ title, lines }, i) => (
    <details key={i} className="hand-log" open={i === 0}>
      <summary>
        {title}
        <span>{lines.at(-1)}</span>
      </summary>
      <ol className="history">
        {lines.map((line, j) => (
          <li key={j}>{line}</li>
        ))}
      </ol>
    </details>
  ));
}

function caption(record: TableRecord) {
  const date = record.endedAt
    ? new Date(record.endedAt).toLocaleString("zh-CN", {
        dateStyle: "medium",
        timeStyle: "short",
      })
    : "旧版牌局";
  return [
    date,
    record.config.digital ? "电子牌" : "实体牌",
    record.num + " 手",
  ].join(" · ");
}

function ArchiveList({
  s,
  select,
}: {
  s: Session;
  select: (record: TableRecord) => void;
}) {
  const [records, setRecords] = useState<TableRecord[]>();
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    let active = true;
    archives(s).then(
      (items) => {
        if (active) setRecords(items);
      },
      () => {
        if (active) setFailed(true);
      },
    );
    return () => {
      active = false;
    };
  }, [s]);
  if (failed) return <p role="alert">暂时无法读取历史牌局，请稍后再试。</p>;
  if (!records) return <p role="status">正在读取牌局…</p>;
  if (!records.length)
    return <p>暂无历史牌局。结束本桌后，可在这里查看结算和每手记录。</p>;
  return (
    <div className="menu-list">
      {records.map((record) => (
        <button
          className="ink archive-row"
          key={record.rev}
          onClick={() => select(record)}
        >
          <span>
            <b>{caption(record)}</b>
            {[...record.config.players, ...record.left]
              .map((p) => p.name)
              .join("、")}
            <small>
              结束时盲注 {fmt(record.config.small)} / {fmt(record.config.big)}
            </small>
          </span>
          <ChevronRight />
        </button>
      ))}
    </div>
  );
}

export function Help({
  s,
  v,
  close,
}: {
  s: Session;
  v: View | null;
  close: () => void;
}) {
  const [page, open] = useState<
    "牌型大小" | "玩法说明" | "本桌记录" | "历史牌局"
  >("牌型大小");
  const [selected, select] = useState<TableRecord>();
  const title = selected ? "牌局详情" : page;
  const back = () => (selected ? select(undefined) : open("牌型大小"));
  return (
    <Frame
      key={title}
      title={title}
      kind={page === "牌型大小" ? "guide" : "reference"}
      onClose={close}
      onBack={page === "牌型大小" ? undefined : back}
    >
      {page === "牌型大小" ? (
        <>
          <Rankings />
          <div className="guide-links">
            <button className="ink" onClick={() => open("玩法说明")}>
              玩法说明
            </button>
            {(v || s.closed) && (
              <button className="ink" onClick={() => open("本桌记录")}>
                本桌记录
              </button>
            )}
            <button className="ink" onClick={() => open("历史牌局")}>
              历史牌局
            </button>
          </div>
        </>
      ) : (
        <div className="reference-body">
          {page === "玩法说明" && (
            <>
              <ComparisonRules />
              <Instructions />
            </>
          )}
          {page === "本桌记录" && (
            <>
              <Ledger s={s} v={v} />
              <HandLog entries={[...s.history, ...s.events]} />
            </>
          )}
          {page === "历史牌局" &&
            (selected ? (
              <>
                <b>{caption(selected)}</b>
                <Ledger s={selected} />
                <HandLog entries={selected.history} />
              </>
            ) : (
              <ArchiveList s={s} select={select} />
            ))}
        </div>
      )}
    </Frame>
  );
}
