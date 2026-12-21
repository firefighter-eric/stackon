import { createRoot } from "react-dom/client";
import { init, view } from "./engine.ts";
import { load } from "./storage.ts";
import { App } from "./App.tsx";
import "./styles.css";
import "./dialogs.css";

const root = createRoot(document.getElementById("root")!);
async function boot() {
  try {
    const [session] = await Promise.all([
      load(),
      fetch("./stackon.wasm")
        .then((r) => r.arrayBuffer())
        .then(init),
    ]);
    if (session.hand) view(session.hand);
    root.render(<App initial={session} />);
    if (import.meta.env.PROD && "serviceWorker" in navigator) {
      navigator.serviceWorker
        .register("./sw.js")
        .catch(() => window.dispatchEvent(new Event("offline-failed")));
    }
  } catch {
    root.render(
      <main className="startup">
        牌桌暂时无法载入。请确认浏览器允许本地存储，联网后重试。已有牌局会保留。
        <button className="game-btn" onClick={() => location.reload()}>
          重新载入
        </button>
      </main>,
    );
  }
}
void boot();
