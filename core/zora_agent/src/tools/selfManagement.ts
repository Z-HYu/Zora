import { sqlite } from "../database/db";
import {
  approvalRepository,
  auditRepository,
  eventRepository,
  runRepository,
  threadRepository,
  skillRepository,
  toolCallRepository,
} from "../database/repository";
import { createZoraEvent } from "../events/protocol";
import { runStore } from "../agent/store";
import type { RunState, ToolCallRequest } from "../agent/state";
import {
  cutoffFor,
  DELETE,
  type ManagementRequest,
  PREVIEW,
  SELF_MANAGEMENT,
  STATUS,
} from "../skills/selfManagementIntent";
import { throwIfAborted, type Tool } from "./types";
import { inspectHistory, unchanged, type HistoryTarget } from "./historyScope";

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
export function expireHistoryApprovals(nextSeq: (runId: string) => number) {
  sqlite.transaction(() => {
    const pending = sqlite.query<{
      id: string;
      run_id: string;
      thread_id: string;
      tool_call_id: string;
      skill_activation_id: string;
      status: string;
    }, [string, string]>(`
      SELECT a.id, a.run_id, r.thread_id, a.tool_call_id, t.skill_activation_id, r.status
      FROM approvals a JOIN tool_calls t ON t.id=a.tool_call_id AND t.run_id=a.run_id
      JOIN runs r ON r.id=a.run_id
      WHERE a.status='pending' AND t.skill_id=? AND t.tool_name=?`).all(SELF_MANAGEMENT, DELETE);
    for (const row of pending) {
      const reason = "Agent 已重启，请重新预览并确认清理范围。";
      const details = { approval_id: row.id, tool_call_id: row.tool_call_id, reason };
      const options = { runId: row.run_id, threadId: row.thread_id, source: "system" } as const;
      const seq = nextSeq(row.run_id);
      approvalRepository.resolveApproval(row.id, "cancelled");
      toolCallRepository.completeToolCall(row.tool_call_id, { reason }, "cancelled");
      skillRepository.completeSkillActivation(row.skill_activation_id, "cancelled");
      eventRepository.addEvent(createZoraEvent("approval.expired", seq, details, options));
      auditRepository.addAuditEvent(row.run_id, "system", "approval.expired", details);
      if (row.status === "waiting_for_approval") {
        runRepository.updateRunStatus(row.run_id, "cancelled");
        eventRepository.addEvent(
          createZoraEvent("run.cancelled", seq + 1, { status: "cancelled", reason }, options),
        );
      }
    }
  }).immediate();
}

export function managementTool(name: string, description: string, risk: "low" | "high"): Tool {
  return {
    name,
    description,
    risk,
    inputSchema: {
      type: "object",
      properties: { scope: { type: "string" }, count: { type: "integer" }, cutoff: { type: "string" } },
    },
    async execute(input, signal, context) {
      throwIfAborted(signal);
      const operation = operations.get(input);
      const state = context && runStore.get(context.runId);
      if (
        !operation || !context || !state || state.remote || state.browser || state.status !== "running" ||
        state.activeSkillId !== SELF_MANAGEMENT || state.traceId !== operation.traceId ||
        context.runId !== operation.runId || context.toolCallId !== operation.callId ||
        name !== operation.name
      ) {
        throw new Error("需要本机自管理技能发起的有效请求");
      }
      operations.delete(input);
      if (
        name === DELETE &&
        !sqlite.query("SELECT 1 FROM approvals WHERE run_id=? AND tool_call_id=? AND status='approved'")
          .get(context.runId, context.toolCallId)
      ) throw new Error("未批准清理");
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
    message: `已永久删除 ${deleted.length} 条历史对话。${
      skipped ? "另有 " + skipped + " 条已变化或不存在，已跳过。" : ""
    }${retained}长期记忆、审计记录和用户文件已保留。`,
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
    message:
      `Zora 正在本机运行。共有 ${row.total} 条对话（含当前对话），${row.pending} 项待审批操作，已启用 ${row.enabled}/${row.skills} 个技能。`,
  };
}

export class ManagementTurn {
  private targets: HistoryTarget[] = [];
  private breakdown = "";
  private last?: ToolCallRequest;
  private readonly cutoff?: Date;
  private readonly traceId: string;
  constructor(
    private state: RunState,
    private request: ManagementRequest,
    private notify?: (ids: string[]) => void,
  ) {
    this.traceId = state.traceId!;
    if ("before" in request) this.cutoff = new Date(request.before);
    else if ("amount" in request) this.cutoff = cutoffFor(new Date(), request.amount, request.unit);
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
    if (state.remote || state.browser) return { message: "请在运行 Zora 的本机桌面端管理历史对话。" };
    if (last) {
      const obs = state.observations.find((o) => o.toolCallId === last.id);
      if (obs?.kind === "user_denied") return { message: "已取消清理，没有删除任何对话。" };
      if (obs?.kind !== "tool_result") {
        return { message: "自管理操作未完成，请检查权限与技能状态。", failed: true };
      }
      if (last.toolName !== PREVIEW || request.action !== "delete" || !this.targets.length) {
        return { message: (obs.data as Result).message };
      }
    }
    if (request.action === "status") return this.prepare(STATUS, {}, status);
    if (!cutoff) {
      return {
        message:
          "请明确要保留的时间范围，例如“统计 30 天前的历史对话”或“清理 1 个月前的历史对话”。清理前会先请求确认。",
      };
    }
    const before = cutoff.getTime();
    const date = cutoff.toLocaleString("zh-CN", { hour12: false, timeZoneName: "short" });
    const scope = "最后更新早于 " + date + " 的历史对话";
    if (!last) {
      return this.prepare(PREVIEW, { scope, cutoff: cutoff.toISOString() }, () => {
        const { targets, interruptedCount, retained } = inspectHistory(state.threadId, before);
        this.targets = targets;
        const count = this.targets.length;
        this.breakdown = interruptedCount
          ? `（已结束 ${count - interruptedCount} 条，重启前中断 ${interruptedCount} 条）` : "";
        return {
          count,
          interruptedCount,
          message: count
            ? `${scope}可清理 ${count} 条${this.breakdown}。${retained}此步仅预览，未删除任何对话。`
            : `${scope}中没有可清理的记录，无需清理。${retained}`,
        };
      });
    }
    const count = this.targets.length;
    return this.prepare(DELETE, {
      count,
      cutoff: cutoff.toISOString(),
      scope: `永久删除 ${count} 条${scope}${this.breakdown}？不含当前对话、进行中和待审批任务，删除后无法撤销。`,
    }, () => removeReviewed(state.threadId, before, this.targets, this.notify));
  }
}
