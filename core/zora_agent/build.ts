import path from "node:path";
import fs from "node:fs";
import { createHash } from "node:crypto";
import { indexSkill } from "./src/skills/pack";

// Keep the release layout independent of the source checkout.
const output = path.join(import.meta.dir, "build", "agent");
const source = path.resolve(import.meta.dir, "../../skills");
const entries = fs.readdirSync(source, { withFileTypes: true }).filter((e) => e.isDirectory());
for (const id of ["file-organizer", "zora-self-management"]) {
  if (!entries.some((e) => e.name === id)) throw new Error("Missing bundled skill: " + id);
}
const result = await Bun.build({
  entrypoints: [path.join(import.meta.dir, "src/index.ts")],
  target: "bun",
  outdir: output,
});
if (!result.success) throw new AggregateError(result.logs, "Agent build failed");
fs.rmSync(path.join(output, "skills"), { recursive: true, force: true });
const manifest: Record<string, string> = {};
for (const { name } of entries) {
  const from = path.join(source, name);
  const to = path.join(output, "skills", name);
  const metadata = indexSkill(from, name);
  if (metadata.id !== name || metadata.entry !== "SKILL.md") {
    throw new Error("Invalid built-in skill: " + name);
  }
  fs.mkdirSync(to, { recursive: true });
  const bytes = fs.readFileSync(path.join(from, "SKILL.md"));
  if (!bytes.length) throw new Error("Empty built-in resource: SKILL.md");
  fs.writeFileSync(path.join(to, "SKILL.md"), bytes);
  manifest[name + "/SKILL.md"] = createHash("sha256").update(bytes).digest("hex");
}
fs.writeFileSync(path.join(output, "skills.json"), JSON.stringify(manifest, null, 2));
