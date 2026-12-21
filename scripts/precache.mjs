import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { join } from "node:path";
const dir = "apps/chips/dist";
const files = readdirSync(dir, { recursive: true, withFileTypes: true })
  .filter((f) => f.isFile() && f.name !== "sw.js")
  .map((f) =>
    join(f.parentPath, f.name)
      .slice(dir.length + 1)
      .replaceAll("\\", "/"),
  )
  .sort();
const hash = createHash("sha256");
for (const file of files)
  hash.update(file).update(readFileSync(join(dir, file)));
writeFileSync(
  join(dir, "sw.js"),
  'const VERSION="' +
    hash.digest("hex").slice(0, 20) +
    '", URLS=' +
    JSON.stringify(files) +
    ";\n" +
    readFileSync("scripts/worker.js", "utf8"),
);
