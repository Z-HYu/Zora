import { t } from "../../i18n/locale";
import { eventRepository } from "../../database/repository";
import type { RunnerContext } from "../run/runner-context";
import type { RunState, ToolCallRequest } from "../run/state";
import { runStore } from "../run/store";

/** Commit exactly the visible assistant text with its final event, including native calls. */
export async function finishAssistant(
  runtime: RunnerContext,
  state: RunState,
  id: string,
  parentId?: string,
  call?: ToolCallRequest
): Promise<string> {
  const reply = eventRepository.getOpenAssistantReply(state.id);
  if (reply?.id !== id) throw new Error(t("agent.noMessage"));
  const fields = call ? { tool_call_id: call.id, tool_name: call.toolName } : {};
  await runtime.emit(state, "message.completed", {
    message_id: id, role: "assistant", ...fields
  }, "agent", parentId, {
    apply: () => runStore.addMessage(state.id, {
      id,
      role: "assistant",
      content: reply.text,
      toolCallId: call?.id,
      toolName: call?.toolName,
      createdAt: Date.now()
    })
  });
  return reply.text;
}
