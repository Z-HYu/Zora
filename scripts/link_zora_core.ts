/**
 * Create apps/zora_flutter/rust_builder/zora_core_link → core/zora_core.
 *
 * Unix: symlink. Windows: directory junction (no admin / Developer Mode).
 * Never recursive-delete the link: a junction must not walk into zora_core.
 */
import { existsSync, lstatSync, rmSync, symlinkSync } from "fs";
import { spawnSync } from "child_process";
import path from "path";

const repoRoot = path.resolve(import.meta.dir, "..");
const target = path.join(repoRoot, "core", "zora_core");
const link = path.join(
  repoRoot,
  "apps",
  "zora_flutter",
  "rust_builder",
  "zora_core_link"
);

function removeLink(linkPath: string): void {
  if (!existsSync(linkPath)) return;
  const st = lstatSync(linkPath);
  if (process.platform === "win32") {
    // rmdir on a junction removes the link, not the target tree.
    const result = spawnSync("cmd", ["/c", "rmdir", linkPath], {
      encoding: "utf8"
    });
    if (result.status !== 0 && st.isSymbolicLink()) {
      rmSync(linkPath, { force: true });
    }
    return;
  }
  rmSync(linkPath, { force: true });
}

if (!existsSync(target)) {
  console.error(`zora_core not found at ${target}`);
  process.exit(1);
}

removeLink(link);

if (process.platform === "win32") {
  const result = spawnSync("cmd", ["/c", "mklink", "/J", link, target], {
    encoding: "utf8"
  });
  if (result.status !== 0) {
    console.error(result.stdout);
    console.error(result.stderr);
    console.error("Failed to create directory junction for zora_core_link.");
    process.exit(result.status ?? 1);
  }
} else {
  symlinkSync(target, link);
}

console.log(`zora_core_link -> ${target}`);
