import type { ModelMessage } from "../models/types";
import type { Tool } from "../tools/types";
import type { InferencePolicy } from "../models/policy";
import { skillRegistry } from "../skills/registry";
import { toolRegistry } from "../tools/registry";
import type { RunState } from "./state";

export interface ModelContext {
  messages: ModelMessage[];
  tools: Tool[];
  systemPrompt: string;
}

const BASE_SYSTEM = `You are Zora, a local-first automation agent.
You may call tools when needed. Prefer concise answers.
When you need a tool, emit exactly one block in this form (and nothing else before it):
<<<tool_call>>>
{"name":"tool.name","input":{...}}
<<<end>>>
When you have enough information, reply with the final answer as plain text (no tool_call block).
Never invent tool results; wait for observations.`;

const SIMPLE_SYSTEM = `You are Zora, a local-first assistant.
Answer the user directly in clear, concise language.
Do not call tools. Do not emit tool_call blocks. Do not pretend to access the local filesystem.`;

/** Injected when simple task + model cannot disable thinking via API. */
export const NO_THINK_PROMPT = `【简单任务】无需深度思考、无需推理过程，直接简短回答用户。不要输出思考步骤。
[Task mode: simple] Do not use chain-of-thought or deep thinking. Final answer only.`;

export class ContextBuilder {
  build(state: RunState, policy?: InferencePolicy): ModelContext {
    return this.buildInternal(state, {
      allowTools: policy?.allowTools !== false,
      promptSuppressThinking: policy?.promptSuppressThinking === true
    });
  }

  buildSimple(state: RunState, policy?: InferencePolicy): ModelContext {
    return this.buildInternal(state, {
      allowTools: false,
      promptSuppressThinking: policy?.promptSuppressThinking === true
    });
  }

  private buildInternal(
    state: RunState,
    options: { allowTools: boolean; promptSuppressThinking: boolean }
  ): ModelContext {
    const tools = options.allowTools ? toolRegistry.listTools() : [];
    const parts: string[] = [options.allowTools ? BASE_SYSTEM : SIMPLE_SYSTEM];

    if (options.promptSuppressThinking) {
      parts.push(NO_THINK_PROMPT);
    }

    if (options.allowTools && state.activeSkillId) {
      const skill = skillRegistry.getSkill(state.activeSkillId);
      if (skill?.instructions) {
        parts.push(
          `Skill instructions for "${skill.metadata.name}":\n\n${skill.instructions}\n\nFollow the skill safety and workflow rules.`
        );
      }
    }

    if (state.privacyMode === "local_only") {
      parts.push(
        "Privacy mode is local_only. Do not suggest uploading private files to cloud services."
      );
    }

    const systemPrompt = parts.join("\n\n");
    const messages: ModelMessage[] = [{ role: "system", content: systemPrompt }];

    for (const msg of state.messages) {
      if (msg.role === "system") continue;
      if (msg.role === "tool") {
        if (!options.allowTools) continue;
        messages.push({
          role: "user",
          content: `[tool_result name=${msg.toolName ?? "unknown"} id=${msg.toolCallId ?? ""}]\n${msg.content}`
        });
        continue;
      }
      messages.push({
        role: msg.role === "assistant" ? "assistant" : "user",
        content: msg.content
      });
    }

    if (options.allowTools) {
      const recentObs = state.observations.slice(-5);
      if (recentObs.length > 0) {
        const lastMsg = state.messages[state.messages.length - 1];
        const lastIsTool = lastMsg?.role === "tool";
        if (!lastIsTool) {
          const obsText = recentObs.map((o) => `- (${o.kind}) ${o.summary}`).join("\n");
          messages.push({
            role: "user",
            content: `Recent observations:\n${obsText}`
          });
        }
      }
    }

    return { messages, tools, systemPrompt };
  }
}

export const contextBuilder = new ContextBuilder();
