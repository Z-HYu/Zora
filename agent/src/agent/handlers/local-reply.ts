import { eventRepository } from "../../database/repository";
import { finishAssistant } from "../inference/assistant-message";
import { completeRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";

/** Publish a local response once, continuing any unfinished message. */
export async function localReply(runtime: RunnerContext, state: RunState, text: string) {
  const signal = runtime.signalFor(state.id);
  const open = eventRepository.getOpenAssistantReply(state.id);
  const id = open?.id ?? crypto.randomUUID();
  const message = { message_id: id, role: "assistant" };
  if (!open) await runtime.emit(state, "message.started", message);
  if (signal.aborted || state.status !== "running") return;
  // Local replies are published as one atomic delta.
  if (!open?.text) await runtime.emit(state, "message.delta", { ...message, delta: text });
  if (signal.aborted || state.status !== "running") return;
  const reply = await finishAssistant(runtime, state, id);
  if (!signal.aborted && state.status === "running") await completeRun(runtime, state.id, reply);
}
