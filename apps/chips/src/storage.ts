import { initial, type Session } from "./game.ts";
const key = "current";
const dbPromise = new Promise<IDBDatabase>((resolve, reject) => {
  const r = indexedDB.open("stackon", 1);
  r.onupgradeneeded = () => r.result.createObjectStore("tables");
  r.onerror = () => reject(r.error);
  r.onsuccess = () => resolve(r.result);
});
export async function load(): Promise<Session> {
  const db = await dbPromise;
  return new Promise((resolve, reject) => {
    const r = db.transaction("tables").objectStore("tables").get(key);
    r.onsuccess = () =>
      r.result && r.result.schema !== 1
        ? reject(new Error("存档版本不兼容"))
        : resolve(r.result ?? initial());
    r.onerror = () => reject(r.error);
  });
}

// A single read/write transaction also serializes two tabs using the same table.
export async function commit(data: Session): Promise<Session> {
  const db = await dbPromise;
  return new Promise((resolve, reject) => {
    const tx = db.transaction("tables", "readwrite");
    const store = tx.objectStore("tables");
    const r = store.get(key);
    const next = { ...data, rev: data.rev + 1 };
    let stale = false;
    r.onsuccess = () => {
      if ((r.result?.rev ?? 0) !== data.rev) {
        stale = true;
        tx.abort();
        return;
      }
      store.put(next, key);
    };
    tx.oncomplete = () => resolve(next);
    tx.onabort = () =>
      reject(
        new Error(
          stale
            ? "另一页面已更新牌桌，请刷新后继续"
            : "本次操作未保存，请检查本地空间后重试",
        ),
      );
  });
}
