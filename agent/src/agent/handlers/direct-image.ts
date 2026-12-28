import { t } from "../../i18n/locale";
import type { ContentPart } from "../../events/protocol";
import type { ImageEndpointConfig } from "../../models/image";
import { imageToolSchema, requestedImageSize } from "../../models/parameterResolver";
import { modelRouter } from "../../models/router";
import { handleToolCall } from "../execution/tool-call";
import { checkBudgets } from "../loop/budgets";
import { completeRun, failRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { AgentMessage, RunState } from "../run/state";
import { runStore } from "../run/store";

/** Only a client-selected image mode or a delimited command bypasses model routing. */
export function isDirectImageRequest(message: AgentMessage, input: ContentPart[]): boolean {
  const textPart = input.find(part => part.type === "text");
  return textPart?.intent === "image.generate" ||
    /^(?:生成(?:一张)?图片|生图|文生图|图生图|image[._]generate)\s*[:：]/i.test(message.content.trimStart());
}

// Resolve only explicit render controls. The original prompt is never rewritten.
export function directImageInput(prompt: string, endpoint: ImageEndpointConfig | null) {
  const props = imageToolSchema(endpoint).properties;
  const options: Record<string, string | number> = { prompt };
  if ("count" in props) {
    const count = /(?:生成|绘制|画|出图)\s*([1-9]\d*|[一二两三四])\s*[张幅]|(?:generate|draw|create)\s+(\d+)\s+(?:images|pictures|photos)/i.exec(prompt);
    const n = count?.[1] ?? count?.[2];
    if (n) options["count"] = ({ 一: 1, 二: 2, 两: 2, 三: 3, 四: 4 } as Record<string, number>)[n] ?? Number(n);
  }
  if (!requestedImageSize(prompt)) {
    const ratio = /\b(1:1|2:3|3:2|3:4|4:3|4:5|5:4|9:16|16:9|21:9)\b/.exec(prompt)?.[1] ??
      (/竖版|竖屏|纵向/.test(prompt) ? "9:16" : /横版|横屏|横向/.test(prompt) ? "16:9" : undefined);
    if (ratio && "aspectRatio" in props) options["aspectRatio"] = ratio;
    if (ratio && "size" in props && /^gpt-image-/i.test(endpoint?.modelId ?? "")) {
      const [w, h] = ratio.split(":").map(Number);
      options["size"] = w === h ? "1024x1024" : w! > h! ? "1536x1024" : "1024x1536";
    }
  }
  return options;
}

/** Execute an image-only turn once, including across pauses and approvals. */
export async function executeDirectImage(runtime: RunnerContext, state: RunState, user: AgentMessage) {
  const signal = runtime.signalFor(state.id);
  let id = runtime.imageCalls.get(user);
  if (!id) {
    const budget = checkBudgets(state, false);
    if (!budget.ok) return failRun(runtime, state.id, budget.reason ?? t("agent.limit"));
    // Model-selected image turns already recorded their route during preparation.
    if (!runtime.turnRoutes.has(state)) {
      const routeStart = Date.now();
      const started = await runtime.emit(state, "step.started", { step_name: "task_route", step_id: "route" }, "system");
      if (signal.aborted) return;
      await runtime.emit(state, "step.finished", {
        step_name: "task_route", step_id: "route", complexity: "simple", intent: "execution",
        source: "explicit", reason: "image_direct", thinking: "off", tool_mode: "selective",
        tool_names: ["image_generate"], execution_mode: "local", route_model_calls: 0, duration_ms: Date.now() - routeStart
      }, "system", started.event_id);
    }
    if (signal.aborted || state.status !== "running" || runtime.imageCalls.has(user)) return;
    runStore.incrementSteps(state.id);
    id = crypto.randomUUID();
    runtime.imageCalls.set(user, id);
    const input = directImageInput(user.content, modelRouter.getActiveImageEndpoint());
    if (!await handleToolCall(runtime, state.id, {
      id, runId: state.id, toolName: "image_generate", input, createdAt: Date.now()
    }, true)) return;
  }
  if (signal.aborted || state.status !== "running") return;
  // Resuming an approved or paused request must never generate a second image.
  const outcome = state.messages.findLast(m => m.role === "tool" && m.toolCallId === id);
  if (!outcome) return;
  if (outcome.toolStatus !== "completed") return failRun(runtime, state.id, outcome.content);
  await completeRun(runtime, state.id, "");
}
