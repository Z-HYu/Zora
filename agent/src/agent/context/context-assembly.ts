import { threadSummaryRepository } from "../../database/repository";
import { logger } from "../../host/logger";
import type { InferencePolicy } from "../../models/policy";
import { modelRouter } from "../../models/router";
import type { ModelBackend } from "../../models/types";
import { getKillAbortSignal } from "../../security";
import { failRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";
import { ContextBudgetExceededError, contextBuilder, type ModelContext } from "./context-builder";
import { isLlmCompactionEnabled, summarizeBatchWithLlm } from "./llm-compactor";

/** Build the model input, compact history as needed and publish context usage. */
export async function assembleContextWithTelemetry(
  runtime: RunnerContext,
  state: RunState,
  policy: InferencePolicy,
  backend: ModelBackend,
  signal: AbortSignal,
  replyPrefix?: string
): Promise<ModelContext | null> {
  const contextWindow =
    state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
  const isCloudModel = modelRouter.isCloudBackend(backend);
  const buildOptions = { backend, contextWindow, isCloudModel, replyPrefix };

  let context: ModelContext;
  try {
    context = contextBuilder.build(state, policy, buildOptions);
  } catch (err) {
    if (err instanceof ContextBudgetExceededError) {
      logger.error("context", "Context budget exceeded before model call", {
        runId: state.id,
        estimatedTokens: err.estimatedTokens,
        availableInputBudget: err.availableInputBudget,
        contextWindow: err.contextWindow
      });
      await failRun(runtime, state.id, err.message);
      return null;
    }
    throw err;
  }

  let llmSummarized = false;
  const initialCompaction = context.budget.compaction;
  const llmEnabled = isLlmCompactionEnabled(
    state.enableLlmCompaction ?? runtime.options.enableLlmCompaction
  );
  if (
    llmEnabled &&
    initialCompaction.compacted &&
    initialCompaction.strategy === "rolling_summary" &&
    initialCompaction.summary &&
    context.compactionArchivedBatch?.length &&
    // Reserve the final call for the assistant after routing and optional compaction.
    state.counters.modelCalls + 1 < state.budgets.maxModelCalls &&
    runStore.get(state.id)?.status === "running" &&
    backend.type !== "mock" &&
    modelRouter.validatePrivacyPolicy(backend, state.privacyMode)
  ) {
    runStore.incrementModelCalls(state.id);
    const semantic = await summarizeBatchWithLlm({
      archivedBatch: context.compactionArchivedBatch,
      previousSummary: state.compactionSummary,
      backend,
      privacyMode: state.privacyMode,
      modelId: state.modelId,
      enabled: true,
      signal: AbortSignal.any([getKillAbortSignal(), signal])
    });
    if (signal.aborted) return null;
    if (semantic) {
      llmSummarized = true;
      const enriched = {
        ...initialCompaction.summary,
        mode: "llm" as const,
        semantic
      };
      runStore.update(state.id, { compactionSummary: enriched });
      const refreshed = runStore.require(state.id);
      context = contextBuilder.build(refreshed, policy, buildOptions);
      if (context.budget.compaction.summary) {
        context.budget.compaction.summary = {
          ...context.budget.compaction.summary,
          mode: "llm",
          semantic
        };
      } else {
        context.budget.compaction.summary = enriched;
      }
    }
  }

  const { budget } = context;

  if (initialCompaction.compacted || budget.compaction.compacted || llmSummarized) {
    const summary = budget.compaction.summary ?? initialCompaction.summary;
    const strategy = initialCompaction.compacted
      ? initialCompaction.strategy
      : budget.compaction.strategy;
    const beforeTokens = initialCompaction.compacted
      ? initialCompaction.beforeTokens
      : budget.compaction.beforeTokens;
    const afterTokens = budget.compaction.afterTokens;
    const droppedMessages = initialCompaction.compacted
      ? initialCompaction.droppedCount
      : budget.compaction.droppedCount;
    if (summary) {
      runStore.update(state.id, { compactionSummary: summary });
      threadSummaryRepository.saveSummary({
        id: crypto.randomUUID(),
        threadId: state.threadId,
        summary,
        compactedUpToMessageId: summary.compactedUpToMessageId,
        messageCount: summary.messageCount,
        beforeTokens,
        afterTokens
      });
    }
    await runtime.emit(
      state,
      "context.compacted",
      {
        strategy,
        before_tokens: beforeTokens,
        after_tokens: afterTokens,
        dropped_messages: droppedMessages,
        llm_summarized: llmSummarized
      },
      "system"
    );
    logger.info("context", `Context compacted for run=${state.id}`, {
      strategy,
      beforeTokens,
      afterTokens,
      droppedMessages,
      llmSummarized
    });
  }

  if (signal.aborted) return null;
  if (budget.injectedMemoryIds.length > 0 && state.counters.modelCalls === 0) {
    await runtime.emit(
      state,
      "memory.injected",
      {
        memory_ids: budget.injectedMemoryIds,
        kinds: budget.injectedMemoryKinds,
        tokens: budget.breakdown.memory
      },
      "system"
    );
  }

  if (signal.aborted) return null;
  await runtime.emit(
    state,
    "context.assembled",
    {
      context_window: budget.contextWindow,
      estimated_tokens: budget.estimatedTokens,
      utilization: budget.utilization,
      breakdown: budget.breakdown,
      injected_memory_count: budget.injectedMemoryIds.length
    },
    "system"
  );

  return context;
}
