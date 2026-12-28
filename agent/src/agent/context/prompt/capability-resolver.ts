import { managementTools, SELF_MANAGEMENT } from '../../../skills/selfManagementIntent';
import { getAutomationAdapter, LinuxAutomationAdapter } from '../../../automation';
import { modelRouter, validateEndpointPrivacy } from '../../../models/router';
import type { ModelBackend } from '../../../models/types';
import { policyEngine } from '../../../policies/engine';
import { isKillSwitchEngaged } from '../../../security/kill';
import { toolRegistry } from '../../../tools/registry';
import type { Tool } from '../../../tools/types';
import type { RunState } from '../../run/state';

/** 工具在当前会话中的可用状态。`configured` 仅表示已配置，`requires_approval` 表示执行前仍需审批。 */
export type CapabilityStatus =
  | 'available' | 'configured' | 'requires_approval' | 'not_configured'
  | 'blocked_by_privacy' | 'blocked_by_policy' | 'paused' | 'unsupported';

/** 构建提示词时读取的会话能力快照，区分可向用户说明的能力和本轮候选工具。 */
export interface CapabilitySnapshot {
  /** 可放入提示词的对话模型标识，格式不符合要求时为 `unknown`。 */
  chatModel: string;
  /** 图像生成端点的模型标识。即使隐私策略阻止调用，仍可展示已配置的模型。 */
  imageModel?: string;
  /** 当前会话可见的工具及状态，包含被策略阻止或暂不可用的工具。 */
  capabilities: {
    /** 工具注册表中的名称。 */
    name: string;
    /** 结合暂停状态、策略、端点配置和平台支持得出的结果。 */
    status: CapabilityStatus;
  }[];
  /** 会话允许列出的候选工具，含需审批的工具，后续还要按本轮策略和技能筛选。 */
  eligibleTools: Tool[];
}

// Only include model identifiers, never display names, URLs, keys or arbitrary instructions.
function modelLabel(value: unknown): string {
  return typeof value === 'string' && /^[a-z0-9][a-z0-9._:/-]{0,95}$/i.test(value) &&
    !value.includes('://') ? value : 'unknown';
}

/** 根据当前运行环境和会话限制解析工具可用性。 */
export class CapabilityResolver {
  /** 每次调用重新读取配置和策略，未指定后端时按运行中的模型 ID 选择后端。 */
  resolve(state: RunState, backend: ModelBackend = modelRouter.getBackend(state.modelId)): CapabilitySnapshot {
    const registered = toolRegistry.listTools().filter((tool) =>
      !managementTools.has(tool.name) || (!state.remote && !state.browser && state.activeSkillId === SELF_MANAGEMENT));
    const image = registered.some((t) => t.name === 'image_generate')
      ? modelRouter.getActiveImageEndpoint() : null;
    const paused = isKillSwitchEngaged();
    const eligibleTools: Tool[] = [];
    const capabilities = registered.map((tool) => {
      const decision = policyEngine.evaluate(tool.name, tool.risk, state.privacyMode, {
        remote: state.remote,
      });
      let status: CapabilityStatus;
      if (paused) status = 'paused';
      else if (decision === 'denied') status = 'blocked_by_policy';
      else if (tool.name === 'image_generate' && !image) status = 'not_configured';
      else if (tool.name === 'image_generate' && image &&
        !validateEndpointPrivacy(image.endpoint, state.privacyMode).allowed) {
        status = 'blocked_by_privacy';
      } else if (tool.name === 'screen_capture' && getAutomationAdapter() instanceof LinuxAutomationAdapter) {
        status = 'unsupported';
      } else {
        status = decision === 'requires_approval' ? decision
          : tool.name === 'image_generate' ? 'configured' : 'available';
        eligibleTools.push(tool);
      }
      return { name: tool.name, status };
    });
    return {
      chatModel: backend.type === 'mock' ? 'mock'
        : modelLabel('modelId' in backend ? backend.modelId : backend.id),
      imageModel: image ? modelLabel(image.modelId) : undefined,
      capabilities,
      eligibleTools,
    };
  }
}

export const capabilityResolver = new CapabilityResolver();
