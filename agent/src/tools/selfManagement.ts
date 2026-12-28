import { currentLocale, normalizeLocale, t, withLocale } from '../i18n/locale';
import { sqlite } from '../database/db';
import {
  approvalRepository,
  auditRepository,
  eventRepository,
  runRepository,
  threadRepository,
  skillRepository,
  toolCallRepository,
} from '../database/repository';
import { createZoraEvent } from '../events/protocol';
import { runStore } from '../agent/run/store';
import type { RunState, ToolCallRequest } from '../agent/run/state';
import {
  cutoffFor,
  DELETE,
  type ManagementRequest,
  PREVIEW,
  SELF_MANAGEMENT,
  STATUS,
} from '../skills/selfManagementIntent';
import { throwIfAborted, type Tool } from './types';
import { inspectHistory, unchanged, type HistoryTarget } from './historyScope';

interface Result {
  message: string;
  count?: number;
  skipped?: number;
  interruptedCount?: number;
}
type Step = { call: ToolCallRequest } | { message: string; failed?: boolean };
type Operation = { runId: string; traceId: string; callId: string; name: string; execute: () => Result };
// Only the host can create a live invocation. A JSON call or a replay cannot reconstruct this binding.
const operations = new WeakMap<object, Operation>();

// The reviewed IDs only exist in memory. A new process must never reconstruct the batch from a cutoff.
export function expireHistoryApprovals() {
  sqlite.transaction(() => {
    const pending = sqlite.query<{
      id: string;
      run_id: string;
      tool_call_id: string;
      skill_activation_id: string;
      status: string;
      locale: string;
    }, [string, string]>(`
      SELECT a.id, a.run_id, a.tool_call_id, t.skill_activation_id, r.status, r.locale
      FROM approvals a JOIN tool_calls t ON t.id=a.tool_call_id AND t.run_id=a.run_id
      JOIN runs r ON r.id=a.run_id
      WHERE a.status='pending' AND t.skill_id=? AND t.tool_name IN (?, 'zora.history.delete')`).all(SELF_MANAGEMENT, DELETE);
    for (const row of pending) {
      const reason = withLocale(normalizeLocale(row.locale), () => t('history.expired'));
      const details = { approval_id: row.id, tool_call_id: row.tool_call_id, reason };
      const { seq, threadId, runSeq } = eventRepository.getNextPosition(row.run_id);
      const options = { runId: row.run_id, threadId, runSeq, source: 'system' } as const;
      approvalRepository.resolveApproval(row.id, 'cancelled');
      toolCallRepository.completeToolCall(row.tool_call_id, { reason }, 'cancelled');
      skillRepository.completeSkillActivation(row.skill_activation_id, 'cancelled');
      eventRepository.append(createZoraEvent('approval.expired', seq, details, options));
      auditRepository.addAuditEvent(row.run_id, 'system', 'approval.expired', details);
      if (row.status === 'waiting_for_approval') {
        runRepository.updateRunStatus(row.run_id, 'cancelled');
        eventRepository.append(
          createZoraEvent('run.cancelled', seq + 1, { status: 'cancelled', reason }, options),
        );
      }
    }
  }).immediate();
}

/** Register a local-only tool whose description follows the caller's locale across runs. */
export function managementTool(name: string, description: () => string, risk: 'low' | 'high'): Tool {
  return {
    name,
    get description() { return description(); },
    risk,
    inputSchema: {
      type: 'object',
      properties: { scope: { type: 'string' }, count: { type: 'integer' }, cutoff: { type: 'string' } },
    },
    async execute(input, signal, context) {
      throwIfAborted(signal);
      const operation = operations.get(input);
      const state = context && runStore.get(context.runId);
      if (
        !operation || !context || !state || state.remote || state.browser || state.status !== 'running' ||
        state.activeSkillId !== SELF_MANAGEMENT || state.traceId !== operation.traceId ||
        context.runId !== operation.runId || context.toolCallId !== operation.callId ||
        name !== operation.name
      ) {
        throw new Error(t('history.requiresLocal'));
      }
      operations.delete(input);
      if (
        name === DELETE &&
        !sqlite.query('SELECT 1 FROM approvals WHERE run_id=? AND tool_call_id=? AND status=\'approved\'')
          .get(context.runId, context.toolCallId)
      ) throw new Error(t('history.unapproved'));
      return operation.execute();
    },
  };
}

function removeReviewed(threadId: string, cutoff: number, targets: HistoryTarget[], notify?: (ids: string[]) => void) {
  const { deleted, retained } = sqlite.transaction(() => {
    const plan = inspectHistory(threadId, cutoff);
    const current = new Map(plan.targets.map((t) => [t.id, t]));
    const ids: string[] = [];
    for (const row of targets) {
      if (unchanged(current.get(row.id), row) && threadRepository.deleteThread(row.id)) ids.push(row.id);
    }
    return { deleted: ids, retained: plan.retained };
  }).immediate();
  for (const id of deleted) runStore.deleteThread(id);
  // Only invalidate caches after the entire transaction has committed.
  if (deleted.length) notify?.(deleted);
  const skipped = targets.length - deleted.length;
  return {
    message: t(deleted.length === 1 ? 'history.deletedOne' : 'history.deleted',
      deleted.length, skipped ? t('history.skipped', skipped) : '', retained),
    count: deleted.length,
    skipped,
  };
}

function status(): Result {
  const row = sqlite.query<{ total: number; pending: number; enabled: number; skills: number }, []>(`
    SELECT (SELECT COUNT(*) FROM threads) total, (SELECT COUNT(*) FROM approvals WHERE status='pending') pending,
      (SELECT COUNT(*) FROM skills WHERE enabled=1 AND issue IS NULL) enabled, (SELECT COUNT(*) FROM skills) skills`)
    .get()!;
  return {
    message: t('history.status', row.total, row.pending, row.enabled, row.skills),
  };
}

export class ManagementTurn {
  private targets: HistoryTarget[] = [];
  private breakdown = '';
  private last?: ToolCallRequest;
  private readonly cutoff?: Date;
  private readonly traceId: string;
  constructor(
    private state: RunState,
    private request: ManagementRequest,
    private notify?: (ids: string[]) => void,
  ) {
    this.traceId = state.traceId!;
    if ('before' in request) this.cutoff = new Date(request.before);
    else if ('amount' in request) this.cutoff = cutoffFor(new Date(), request.amount, request.unit);
  }

  private prepare(name: string, input: Record<string, unknown>, execute: () => Result): Step {
    const call = {
      id: crypto.randomUUID(),
      runId: this.state.id,
      toolName: name,
      input: Object.freeze(input),
      createdAt: Date.now(),
    };
    operations.set(input, { runId: call.runId, traceId: this.traceId, callId: call.id, name, execute });
    this.last = call;
    return { call };
  }

  next(): Step {
    const { state, last, request, cutoff } = this;
    if (state.remote || state.browser) return { message: t('history.desktop') };
    if (last) {
      const obs = state.observations.find((o) => o.toolCallId === last.id);
      if (obs?.kind === 'user_denied') return { message: t('history.cancelled') };
      if (obs?.kind !== 'tool_result') {
        return { message: t('history.failed'), failed: true };
      }
      if (last.toolName !== PREVIEW || request.action !== 'delete' || !this.targets.length) {
        return { message: (obs.data as Result).message };
      }
    }
    if (request.action === 'status') return this.prepare(STATUS, {}, status);
    if (!cutoff) {
      return {
        message:
          t('history.range'),
      };
    }
    const before = cutoff.getTime();
    const date = cutoff.toLocaleString(currentLocale() === 'en' ? 'en-US' : 'zh-CN', { hour12: false, timeZoneName: 'short' });
    const scope = t('history.before', date);
    if (!last) {
      return this.prepare(PREVIEW, { scope, cutoff: cutoff.toISOString() }, () => {
        const { targets, interruptedCount, retained } = inspectHistory(state.threadId, before);
        this.targets = targets;
        const count = this.targets.length;
        this.breakdown = interruptedCount
          ? t('history.breakdown', count - interruptedCount, interruptedCount) : '';
        return {
          count,
          interruptedCount,
          message: count
            ? t('history.preview', scope, count, this.breakdown, retained)
            : t('history.none', scope, retained).trimEnd(),
        };
      });
    }
    const count = this.targets.length;
    return this.prepare(DELETE, {
      count,
      cutoff: cutoff.toISOString(),
      scope: t(count === 1 ? 'history.confirmOne' : 'history.confirm', count, scope, this.breakdown),
    }, () => removeReviewed(state.threadId, before, this.targets, this.notify));
  }
}
