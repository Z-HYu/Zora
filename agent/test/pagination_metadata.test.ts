import { afterEach, beforeEach, expect, test } from "bun:test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { setArtifactsDir } from "../src/artifacts";
import { contextBuilder } from "../src/agent/context/context-builder";
import { RunStore } from "../src/agent/run/store";
import { dispatchOutcome } from "../src/agent/execution/tool-outcome";
import { setWorkspaceRoot } from "../src/host";
import { FileReadTool } from "../src/tools/fileRead";

const read = new FileReadTool();
let root: string;

beforeEach(() => {
  root = fs.mkdtempSync(path.join(os.tmpdir(), "zora-page-"));
  setWorkspaceRoot(root);
  setArtifactsDir(path.join(root, "artifacts"));
});

afterEach(() => {
  setArtifactsDir(null);
  setWorkspaceRoot(null);
  fs.rmSync(root, { recursive: true, force: true });
});

async function checkPage(input: Parameters<FileReadTool["execute"]>[0], markers: string[]) {
  const state = new RunStore().create({ input: [{ type: "text", text: "读取下一页" }] });
  const call = { id: "read-page", runId: state.id, toolName: "file.read", input, createdAt: 2 };
  const result = await read.execute(input);
  const outcome = dispatchOutcome(call, { ok: true, result });
  const uri = `artifact://${state.id}/read-page.txt`;
  const { content, ...cursor } = result;
  expect(outcome.observationData).toMatchObject({
    offloaded: true, path: uri, source: { path: input.path, ...cursor }
  });
  expect((await read.execute({ path: uri })).content).toBe(content);
  state.messages.push(
    { id: "call", role: "assistant", content: "Calling tool file.read…", createdAt: 2 },
    { id: "result", role: "tool", toolName: call.toolName, toolCallId: call.id,
      content: outcome.summary, toolStatus: outcome.status, createdAt: 3 }
  );
  const ctx = contextBuilder.build(state, undefined, { contextWindow: 2048, enableMemoryRecall: false });
  const visible = ctx.messages.at(-1)?.content;
  for (const marker of [`path=${input.path}`, uri, ...markers]) expect(visible).toContain(marker);
  expect(outcome.summary.length).toBeLessThan(content.length);
}

test("R4 offloaded character page preserves original cursor and page-only artifact", async () => {
  fs.writeFileSync(path.join(root, "notes.txt"), "a".repeat(3000) + "MIDDLE" + "b".repeat(5994));
  await checkPage({ path: "notes.txt", charOffset: 3000, charLimit: 3000 }, [
    "charOffset=3000", "charEnd=6000", "hasMore=true", "totalChars=9000", "MIDDLE"
  ]);
});

test("R4 offloaded last line page retains the original line range and end-of-file flag", async () => {
  const lines = Array.from({ length: 110 }, (_, i) => `ROW_${i + 1}: ${"行".repeat(40)}`);
  fs.writeFileSync(path.join(root, "lines.txt"), lines.join("\n"));
  await checkPage({ path: "lines.txt", offset: 51, limit: 80 }, [
    "startLine=51", "endLine=110", "totalLines=110", "hasMore=false", "ROW_51:"
  ]);
});
