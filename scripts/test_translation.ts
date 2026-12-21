// Run from the repository root with `bun scripts/test_translation.ts`.
// Real desktop WebView, WS and model adapter. No user settings or paid calls.
import { Database } from "bun:sqlite";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import assert from "node:assert/strict";
import { stripVTControlCharacters } from "node:util";

const root = path.resolve(import.meta.dir, "..");
const home = fs.mkdtempSync(path.join(os.tmpdir(), "zora-translation-"));
let calls = 0;
const localModel = Bun.argv.find(arg => arg.startsWith("--lms="))?.slice(6);
const endpoint = Bun.serve({
  hostname: "127.0.0.1", port: 0, idleTimeout: 60,
  async fetch(req) {
    const body = await req.json() as {model: string; messages: { content: string }[]};
    if (calls !== 0 || body.model !== "test-chat" || body.messages[1]?.content !== "Hello" ||
        !body.messages[0]?.content.includes("中文")) return new Response(null, { status: 400 });
    calls++;
    let chunks = ["你", "好！", "\n</script> ' \" \\"];
    if (localModel) {
      // Optional offline test using an already downloaded model. Keep the
      // user's LM Studio HTTP server and Zora database untouched.
      const model = Bun.spawn(["lms", "chat", localModel, "--offline", "--ttl", "30",
        "--quiet", "--system-prompt", body.messages[0].content, "--prompt", "Hello"],
        { stdout: "pipe", stderr: "inherit", timeout: 30000 });
      // Some CLI versions print a progress bar even with --quiet. The
      // actual answer follows the terminal's last "show cursor" sequence.
      const raw = await new Response(model.stdout).text();
      const text = stripVTControlCharacters(raw.split("\x1b[?25h").at(-1)!).trim();
      if (await model.exited !== 0 || !text) return new Response(null, {status: 502});
      console.log("Local model result:", text.slice(0, 150));
      chunks = [text];
    }
    return new Response(chunks.map(content =>
      "data: " + JSON.stringify({ choices: [{ delta: { content } }] }) + "\n\n"
    ).join("") + "data: [DONE]\n\n", { headers: { "Content-Type": "text/event-stream" } });
  }
});
const free = Bun.listen({ hostname: "127.0.0.1", port: 0, socket: { data() {} } });
const port = free.port;
free.stop(true);
const runtime = Bun.spawn([process.execPath, "src/index.ts"], {
  cwd: path.join(root, "core/zora_agent"), stdout: "inherit", stderr: "inherit",
  env: { ...process.env, ZORA_HOME: home, ZORA_USER: "default",
    ZORA_WORKSPACE: home, ZORA_BIND_HOST: "127.0.0.1", ZORA_AGENT_PORT: String(port) }
});
try {
  for (let i = 0; i < 100 && !fs.existsSync(path.join(home, "state/agent.lock")); i++) await Bun.sleep(100);
  const db = new Database(path.join(home, "users/default/data/zora.db"), { readwrite: true, create: false });
  db.run("INSERT INTO model_endpoints (id,name,endpoint,api_key,model_id,purpose,is_active,created_at) VALUES ('local','Fixture',?,'fixture','test-chat','chat',1,0)",
    ["http://127.0.0.1:" + endpoint.port + "/v1"]);
  const test = Bun.spawn(["flutter", "drive", "--no-pub", "-d", "macos",
    "--driver=test_driver/integration_test.dart", "--target=integration_test/translation_test.dart",
    // Results are collected by the Dart driver, not an XCTest runner.
    "--dart-define=INTEGRATION_TEST_SHOULD_REPORT_RESULTS_TO_NATIVE=false",
    "--dart-define=ZORA_TEST_LIVE=" + Boolean(localModel),
    "--dart-define=ZORA_TEST_PORT=" + port, "--dart-define=ZORA_TEST_STATE=" + path.join(home, "state")
  ], { cwd: path.join(root, "apps/zora_flutter"), stdout: "inherit", stderr: "inherit" });
  assert.equal(await test.exited, 0, "macOS integration failed");
  assert.equal(calls, 1);
  assert.equal(db.query("SELECT id FROM runs").all().length, 0);
  db.close();
} finally {
  runtime.kill();
  await runtime.exited;
  endpoint.stop(true);
  fs.rmSync(home, { recursive: true, force: true });
}
