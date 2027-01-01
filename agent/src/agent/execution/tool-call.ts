import { t } from '../../i18n/locale';
import { toolCallRepository, approvalRepository, runRepository } from '../../database/repository';
import { toolSurface } from '../../events/surfaces';
import { imageLayoutForRequest, requestedImageSize } from '../../models/parameterResolver';
import { modelRouter } from '../../models/router';
import { policyEngine } from '../../policies/engine';
import { getKillAbortSignal, isKillSwitchEngaged } from '../../security';
import { effectiveRisk, canDispatchSkill } from '../../skills/runtime';
import { DELETE } from '../../skills/selfManagementIntent';
import { dispatchTool } from '../../tools/dispatcher';
import type { RunnerContext } from '../run/runner-context';
import type { ToolCallRequest } from '../run/state';
import { runStore } from '../run/store';
import { recordToolOutcome } from './record-outcome';
import { deniedOutcome, dispatchOutcome } from './tool-outcome';

import type { ToolPreparation, ToolRequestSource } from './types';

/** 本地生图和自管理命令沿用单项入口，模型调用由批次调度器统一安排。 */
export async function handleToolCall(
  runtime: RunnerContext,
  runId: string,
  toolCall: ToolCallRequest,
  advertised: boolean,
): Promise<boolean> {
  const state = runStore.require(runId);
  runStore.incrementToolCalls(runId);
  toolCall.skillId = state.activeSkillId;
  const trigger = state.messages.findLast((m) =>
    m.runId === runId && (m.role === 'assistant' || m.role === 'user'),
  );
  if (!trigger) throw new Error(t('agent.toolTrigger'));
  const status = await prepareToolCall(runtime, toolCall, { messageId: trigger.id, advertised, queued: false });
  if (status === 'ready') await executeToolAndRecord(runtime, runId, toolCall);
  return status !== 'suspended';
}

/** 按顺序发布请求和参数，完成策略检查。需要审批时交由审批流程接管该项。 */
export async function prepareToolCall(
  runtime: RunnerContext,
  toolCall: ToolCallRequest,
  { messageId, advertised, queued }: ToolRequestSource,
): Promise<ToolPreparation> {
  const { runId } = toolCall;
  const state = runStore.require(runId);
  const signal = runtime.signalFor(runId);
  const interrupted = () => signal.aborted || runStore.get(runId) !== state || state.status === 'cancelled';
  const risk = effectiveRisk(state, toolCall);
  const persistCall = () => {
    if (queued) {
      if (!toolCallRepository.markRequested(toolCall.id)) throw new Error(t('model.invalidToolCall'));
      return;
    }
    toolCallRepository.addToolCall(
      toolCall.id, runId, messageId, toolCall.toolName, toolCall.input, risk, toolCall.skillId, state.skillActivationId,
    );
  };

  const decision = policyEngine.evaluate(
    toolCall.toolName,
    risk,
    state.privacyMode,
    { remote: state.remote },
  );

  const preview =
    toolCall.input && typeof toolCall.input === 'object'
      ? toolCall.input
      : { value: toolCall.input };

  const blocked = isKillSwitchEngaged() ? deniedOutcome('kill_switch_engaged')
    : decision === 'denied' ? deniedOutcome('tool_denied')
      : !advertised || !canDispatchSkill(state, toolCall) ? dispatchOutcome(toolCall, {
          ok: false, error: t('tool.unavailable'),
        }) : undefined;
  const imageLayout = toolCall.toolName === 'image_generate'
    ? imageLayoutForRequest(modelRouter.getActiveImageEndpoint(), toolCall.input,
        requestedImageSize(state.messages.findLast((m) => m.role === 'user')?.content ?? ''))
    : undefined;
  const summary = toolCall.toolName === DELETE
    ? t('history.name') + ' · ' + (preview as {scope: string}).scope
    : (state.skill ? state.skill.metadata.name + ' · ' : '') + t('tool.request', toolCall.toolName);
  const needsApproval = !blocked && decision === 'requires_approval';
  const requestPayload = {
    message_id: messageId,
    tool_call_id: toolCall.id,
    tool_name: toolCall.toolName,
    risk,
    requires_approval: needsApproval,
    skill_id: toolCall.skillId ?? null,
    ...(imageLayout && { image_layout: imageLayout }),
    preview,
  };
  const approvalId = needsApproval && !toolCall.requested ? crypto.randomUUID() : undefined;
  if (!toolCall.requested) {
    await runtime.emit(state, 'tool.requested', requestPayload, 'system', state.rootEventId, {
      persist: () => {
        persistCall();
        if (approvalId) {
          approvalRepository.addApproval(approvalId, runId, toolCall.id, summary, {
            toolName: toolCall.toolName, risk, ...preview,
          });
          runRepository.updateRunStatus(runId, 'waiting_for_approval');
        }
      },
      apply: () => {
        toolCall.requested = true;
        if (approvalId) runStore.setWaitingForApproval(runId, approvalId, toolCall);
        else if (!queued && !blocked) runStore.update(runId, { approvedToolCall: toolCall });
      },
    });
  }

  // 在事件提交时记录发布进度，暂停恢复时不重复追加已公开的参数。
  const stopped = () => interrupted() || (!!approvalId && state.pendingApprovalId !== approvalId);
  if (stopped()) return 'suspended';
  if (!toolCall.argumentsState) {
    await runtime.emit(state, 'tool.args_delta', {
      tool_call_id: toolCall.id, delta: JSON.stringify(preview),
    }, 'agent', undefined, { apply: () => { toolCall.argumentsState = 'sent'; } });
    if (stopped()) return 'suspended';
  }
  if (toolCall.argumentsState !== 'completed') {
    await runtime.emit(state, 'tool.arguments_completed', { tool_call_id: toolCall.id }, 'agent', undefined, {
      apply: () => { toolCall.argumentsState = 'completed'; },
    });
    if (stopped()) return 'suspended';
  }
  if (approvalId) {
    await runtime.emit(state, 'run.status_changed', { status: 'waiting_for_approval' }, 'system');
    if (stopped()) return 'suspended';
    await runtime.emit(state, 'approval.requested', {
      approval_id: approvalId, tool_call_id: toolCall.id, risk, summary, details: preview,
    }, 'system');
    return 'suspended';
  }
  if (blocked) {
    await recordToolOutcome(runtime, state, toolCall, blocked);
    return 'finished';
  }
  return 'ready';
}

/** 在执行前重新检查授权，先标记为执行中，再分发并提交独立的工具结果。 */
export async function executeToolAndRecord(
  runtime: RunnerContext,
  runId: string,
  toolCall: ToolCallRequest,
): Promise<void> {
  const state = runStore.require(runId);
  if (state.status !== 'running') return;
  const runSig = runtime.signalFor(runId);
  state.executingToolCallIds ??= new Set();
  state.executingToolCallIds.add(toolCall.id);
  const toolStart = Date.now();
  const toolStartEvt = await runtime.emit(
    state,
    'tool.started',
    { tool_call_id: toolCall.id, tool_name: toolCall.toolName },
    'tool',
  );

  if (runSig.aborted || state.status !== 'running') return;
  await runtime.emit(state, 'activity.snapshot', toolSurface(toolCall.id, toolCall.toolName), 'tool', toolStartEvt.event_id);
  if (runSig.aborted || state.status !== 'running') return;
  if (state.approvedToolCall?.id === toolCall.id) runStore.update(runId, { approvedToolCall: undefined });

  if (isKillSwitchEngaged()) {
    await recordToolOutcome(runtime, state, toolCall, deniedOutcome('kill_switch_engaged'), toolStartEvt.event_id);
    return;
  }

  const risk = effectiveRisk(state, toolCall);
  const decision = policyEngine.evaluate(
    toolCall.toolName,
    risk,
    state.privacyMode,
    { remote: state.remote },
  );
  if (decision === 'denied' || !canDispatchSkill(state, toolCall) ||
    (decision === 'requires_approval' && !runtime.approved.has(toolCall))) {
    await recordToolOutcome(runtime, state, toolCall, deniedOutcome('tool_denied'), toolStartEvt.event_id);
    return;
  }

  toolCallRepository.markToolCallRunning(toolCall.id);

  const user = state.messages.findLast((m) => m.role === 'user');
  const direct = user && runtime.imageCalls.get(user) === toolCall.id;
  const dispatch = await dispatchTool(toolCall, {
    imageAttachments: direct ? user.attachments : undefined,
    allowLocalImages: !state.remote && !state.browser,
    exactImageSize: toolCall.toolName === 'image_generate' ? requestedImageSize(user?.content ?? '') : undefined,
    timeoutMs: state.budgets.toolTimeoutMs,
    signal: AbortSignal.any([getKillAbortSignal(), runSig]),
    privacyMode: state.privacyMode,
  });
  if (runStore.get(runId) !== state || state.status !== 'running') return;
  const toolDurationMs = Math.max(0, Date.now() - toolStart);

  await recordToolOutcome(
    runtime,
    state, toolCall, dispatchOutcome(toolCall, dispatch), toolStartEvt.event_id, toolDurationMs,
  );
}
