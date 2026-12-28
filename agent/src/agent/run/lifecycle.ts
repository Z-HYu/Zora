import { t } from '../../i18n/locale';
import { sqlite } from '../../database/db';
import {
  eventRepository,
  toolCallRepository,
  approvalRepository,
  skillRepository,
  runRepository,
} from '../../database/repository';
import { toolUpdate } from '../../events/surfaces';
import { memoryStore } from '../../memory/store';
import { skillRegistry } from '../../skills/registry';
import { SELF_MANAGEMENT } from '../../skills/selfManagementIntent';
import { type RunnerContext, InvalidRunCommand } from './runner-context';
import type { RunState } from './state';
import { runStore } from './store';

/** Stops execution synchronously. The returned promise tracks cancellation publication. */
export function cancelRun(runtime: RunnerContext, runId: string, reason?: string): Promise<RunState> {
  const state = runStore.require(runId);
  if (['completed', 'failed', 'cancelled'].includes(state.status)) return Promise.resolve(state);
  runtime.interrupt(runId);
  const openSurface = eventRepository.openToolSurface(runId);
  if (openSurface) void runtime.emit(state, 'activity.delta', toolUpdate(openSurface, 'cancelled'), 'system');
  const approvalId = state.pendingApprovalId;
  const toolCallId = state.pendingToolCall?.id;
  sqlite.transaction(() => {
    if (approvalId) approvalRepository.resolveApproval(approvalId, 'cancelled');
    toolCallRepository.cancelOpenForRun(runId);
  })();
  runStore.update(runId, {
    status: 'cancelled',
    executingToolCallId: undefined,
    pendingApprovalId: undefined,
    pendingToolCall: undefined,
    approvedToolCall: undefined,
  });
  if (approvalId) {
    void runtime.emit(state, 'approval.resolved', {
      approval_id: approvalId, tool_call_id: toolCallId, decision: 'cancelled',
    }, 'system');
  }
  void completeSkill(runtime, state, 'cancelled');
  const open = eventRepository.getOpenAssistantReply(runId);
  const partial = open?.text.trim() ? open : undefined;
  return runtime.emit(state, 'run.cancelled', {
    status: 'cancelled', reason, ...(partial && { interrupted_message_id: partial.id }),
  }, 'system', state.rootEventId, {
    persist: () => {
      runRepository.updateRunStatus(runId, 'cancelled', { touchThread: reason !== 'interrupted' });
    },
    apply: () => {
      if (partial && !state.messages.some((message) => message.id === partial.id)) {
        runStore.addMessage(runId, {
          id: partial.id, role: 'assistant', content: partial.text,
          status: 'interrupted', createdAt: Date.now(),
        });
      }
    },
  }).then(() => state);
}

/** Suspends model work and resolves after the pause event has been published. */
export function pauseRun(runtime: RunnerContext, runId: string): Promise<RunState> {
  const state = runStore.require(runId);
  if (state.status !== 'running') {
    throw new InvalidRunCommand(t('host.cannotPause', state.status));
  }
  if (state.executingToolCallId) throw new InvalidRunCommand(t('host.toolRunning'));
  return runtime.emit(state, 'run.paused', { status: 'paused' }, 'system', state.rootEventId, {
    persist: () => runRepository.updateRunStatus(runId, 'paused'),
    apply: () => {
      // Finish publishing the immutable user input before suspending the agent loop.
      if (state.rootEventId) {
        runtime.interrupt(runId);
      }
      runStore.update(runId, { status: 'paused' });
    },
  }).then(() => state);
}

/** Commit the running status and optional input before notifying observers. */
export function enterRunning(
  runtime: RunnerContext,
  state: RunState,
  persistInput?: () => void,
  onResumed?: () => void,
) {
  const type = state.status === 'pending' ? 'run.started' : 'run.status_changed';
  return runtime.emit(state, type, { status: 'running' }, 'system', state.rootEventId, {
    persist: () => {
      runRepository.updateRunStatus(state.id, 'running');
      persistInput?.();
    },
    apply: () => {
      runStore.update(state.id, { status: 'running' });
      onResumed?.();
    },
  });
}

/** Complete the run and save an eligible episode after the terminal event. */
export async function completeRun(runtime: RunnerContext, runId: string, finalText: string): Promise<void> {
  const state = runStore.require(runId);
  const managed = state.activeSkillId === SELF_MANAGEMENT;
  await finishRun(runtime, state, 'completed');
  if (!managed && state.status === 'completed') recordEpisodeIfWorthy(state, finalText);
}

/** Commit the terminal event before releasing this thread for its next execution. */
async function finishRun(runtime: RunnerContext, state: RunState, status: 'completed' | 'failed', error?: string) {
  const signal = runtime.currentSignal(state.id);
  await completeSkill(runtime, state, status);
  if (signal?.aborted || runStore.get(state.id) !== state) return;
  await runtime.emit(state, `run.${status}`, {
    status, error, duration_ms: Math.max(0, Date.now() - state.counters.startedAt),
  }, 'system', state.rootEventId, {
    persist: () => runRepository.updateRunStatus(state.id, status),
    apply: () => {
      runtime.release(state.id);
      runStore.update(state.id, { status, error, executingToolCallId: undefined });
    },
  });
}

function recordEpisodeIfWorthy(state: RunState, finalText: string): void {
  // Minimal-write principle: only write episodic summary when tools were executed
  if (state.counters.toolCalls === 0) return;
  const userText = state.messages.findLast((m) => m.role === 'user' && !m.directImage)?.content?.trim() ?? '';
  if (!userText || !finalText.trim()) return;
  try {
    const toolsUsed = Array.from(
      new Set(
        state.observations
          .map((o) => o.toolName)
          .filter((n): n is string => Boolean(n)),
      ),
    );
    const cleanFinal = finalText
      .replace(/\[tool_result[^\]]*\][\s\S]*/g, '')
      .replace(/\s+/g, ' ')
      .trim()
      .slice(0, 180);
    const title = userText.slice(0, 80);
    const tools = toolsUsed.join(t('list.separator'));
    const episodeSummary = cleanFinal
      ? t('agent.episode', title, tools, cleanFinal)
      : t('agent.episodeBrief', title, tools);
    memoryStore.write({
      kind: 'episode',
      content: episodeSummary,
      summary: episodeSummary,
      source: 'agent',
      scope: 'device',
      privacyClass: 'private',
      ttlMs: 60 * 24 * 60 * 60 * 1000,
      metadata: { runId: state.id, tools: toolsUsed },
    });
  } catch {
    // Never fail a completed run if episode memory write hits a safety guard
  }
}

/** Commit a failure and release active skill resources. */
export function failRun(runtime: RunnerContext, runId: string, error: string): Promise<void> {
  return finishRun(runtime, runStore.require(runId), 'failed', error);
}

async function completeSkill(runtime: RunnerContext, state: RunState, status: 'completed' | 'failed' | 'cancelled') {
  const id = state.skillActivationId;
  const pack = state.skill;
  if (!id || !pack) return;
  await runtime.emit(state, 'skill.completed', {
    status, skill_id: pack.metadata.id, activation_id: id, version: pack.metadata.version, digest: pack.digest,
  }, 'system', state.rootEventId, {
    persist: () => skillRepository.completeSkillActivation(id, status),
    apply: () => {
      runtime.managementTurns.delete(state);
      state.skillActivationId = undefined;
      state.skill = undefined;
      state.activeSkillId = undefined;
      skillRegistry.release(pack);
    },
  });
}
