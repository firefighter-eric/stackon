import { copyFileSync } from "node:fs";
import { join } from "node:path";
copyFileSync(
  join(
    process.env.CARGO_TARGET_DIR || "target",
    "wasm32-unknown-unknown/release/stackon_web.wasm",
  ),
  "apps/chips/public/stackon.wasm",
);
