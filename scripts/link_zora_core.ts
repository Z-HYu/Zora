/**
 * Create client/rust_builder/zora_core_link → native.
 *
 * Unix: symlink. Windows: directory junction (no admin / Developer Mode).
 * A junction must never be traversed when replacing the link.
 */
import { existsSync, lstatSync, readFileSync, rmSync, symlinkSync } from "fs";
import { spawnSync } from "child_process";
import path from "path";

const repoRoot = path.resolve(import.meta.dir, "..");
const target = path.join(repoRoot, "native");
const link = path.join(repoRoot, "client", "rust_builder", "zora_core_link");

const relativeTarget = path.relative(path.dirname(link), target);

function removeLink(linkPath: string): void {
  const st = lstatSync(linkPath, { throwIfNoEntry: false });
  if (!st) return;
  if (!st.isSymbolicLink()) {
    // Git on Windows can check out a symlink as a text file containing its target.
    if (st.isFile() && readFileSync(linkPath, "utf8").trim() === relativeTarget.split(path.sep).join("/")) {
      rmSync(linkPath);
      return;
    }
    throw new Error(`Refusing to replace a non-link at ${linkPath}`);
  }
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

if (!existsSync(path.join(target, "Cargo.toml"))) {
  console.error(`Native Rust crate not found at ${target}`);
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
  symlinkSync(relativeTarget, link);
}

console.log(`zora_core_link -> ${target}`);
