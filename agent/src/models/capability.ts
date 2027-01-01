/** 模型提供方标识，用于选择能力预设和请求适配规则，详见 `docs/agent-task-routing.md`。 */
export type ModelProvider =
  | 'mock'
  | 'openai'
  | 'openai_compatible'
  | 'anthropic'
  | 'gemini'
  | 'ollama'
  | 'custom'
  | 'zhipu'
  | 'deepseek'
  | 'qwen'
  | 'moonshot'
  | 'minimax'
  | 'siliconflow'
  | 'volcengine'
  | 'xai'
  | 'together';

/** 请求中控制思考模式的方式。`none` 表示未指定控制参数，`custom` 使用提供方或自定义规则。 */
export type ThinkingControl =
  | 'none'
  | 'deepseek_thinking'
  | 'openai_effort'
  | 'anthropic_thinking'
  | 'ollama_think'
  | 'custom';

/** 模型的默认思考偏好。任务采用自动模式时，支持思考的模型仅在此值为 `off` 时默认关闭思考。 */
export type DefaultThinking = 'off' | 'auto' | 'on';

/** 模型端点的用途，供路由器区分对话、图像生成和向量嵌入服务。 */
export type ModelPurpose = 'chat' | 'image_generation' | 'embedding';

/** 去除首尾空白并忽略大小写解析模型用途，缺失或无法识别时按 `chat` 处理。 */
export function parsePurpose(raw?: unknown): ModelPurpose {
  const s = String(raw ?? 'chat')
    .trim()
    .toLowerCase();
  if (s === 'image_generation' || s === 'embedding') return s;
  return 'chat';
}

/** 单个模型端点的能力配置，供推理策略选择思考模式、请求适配器生成对应参数。 */
export interface ModelCapability {
  /** 端点的参数配置。其中 `thinking` 显式设为 `on` 或 `off` 时优先于任务偏好。 */
  parameters?: import('./registry').Parameters;
  /** 端点配置的提供方，请求适配器还可根据实际地址识别提供方。 */
  provider: ModelProvider;
  /** 模型是否支持思考模式。为假时，推理策略始终选择 `off`。 */
  supportsThinking: boolean;
  /** 是否允许通过请求参数关闭思考。支持思考但无法显式关闭时，策略会通过提示词要求省略思考过程。 */
  supportsDisableThinking: boolean;
  /** 适配器选择思考控制字段时使用的协议标识。 */
  thinkingControl: ThinkingControl;
  /** 关闭思考时使用的值或自定义键值对，如 `none` 或 `enable_thinking=false`。 */
  thinkingOffValue?: string | null;
  /** 任务选择 `auto` 且端点参数未明确指定开关时采用的思考偏好。 */
  defaultThinking: DefaultThinking;
  /** 是否对该端点启用原生工具调用。省略时使用提示词协议，工具权限仍由运行时策略决定。 */
  supportToolCalling?: boolean;
}

/** 无专用预设时采用的基础配置，默认关闭思考且不指定控制参数。 */
export const DEFAULT_CAPABILITY: ModelCapability = {
  provider: 'openai_compatible',
  supportsThinking: false,
  supportsDisableThinking: false,
  thinkingControl: 'none',
  thinkingOffValue: null,
  defaultThinking: 'off',
};

/** 返回所选提供方的初始能力配置，供新增模型或补齐缺失配置时使用。 */
export function capabilityPresetFor(provider: ModelProvider): ModelCapability {
  switch (provider) {
    case 'mock':
      return {
        provider: 'mock',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'none',
        defaultThinking: 'auto',
      };
    case 'openai':
      return {
        provider: 'openai',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'openai_effort',
        thinkingOffValue: 'none',
        defaultThinking: 'auto',
      };
    case 'anthropic':
      return {
        provider: 'anthropic',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'anthropic_thinking',
        thinkingOffValue: null,
        defaultThinking: 'auto',
      };
    case 'ollama':
      return {
        provider: 'ollama',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'ollama_think',
        thinkingOffValue: 'false',
        defaultThinking: 'off',
      };
    case 'gemini':
      return {
        provider: 'gemini',
        supportsThinking: true,
        supportsDisableThinking: false,
        thinkingControl: 'none',
        defaultThinking: 'auto',
      };
    case 'deepseek':
      return {
        provider: 'deepseek',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'deepseek_thinking',
        thinkingOffValue: 'disabled',
        defaultThinking: 'auto',
      };
    case 'qwen':
      return {
        provider: 'qwen',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'custom',
        thinkingOffValue: 'enable_thinking=false',
        defaultThinking: 'auto',
      };
    case 'zhipu':
      return {
        provider: 'zhipu',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'custom',
        defaultThinking: 'auto',
      };
    case 'moonshot':
      return {
        provider: 'moonshot',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'custom',
        thinkingOffValue: 'enable_thinking=false',
        defaultThinking: 'auto',
      };
    case 'minimax':
      return {
        provider: 'minimax',
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: 'custom',
        thinkingOffValue: 'enable_thinking=false',
        defaultThinking: 'auto',
      };
    default:
      return { ...DEFAULT_CAPABILITY, provider };
  }
}

/** 按提供方标识精确匹配，缺失或未知时回退到 `openai_compatible`。 */
export function parseProvider(raw: unknown): ModelProvider {
  const s = String(raw ?? 'openai_compatible');
  const allowed: ModelProvider[] = [
    'mock',
    'openai',
    'openai_compatible',
    'anthropic',
    'gemini',
    'ollama',
    'custom',
    'zhipu',
    'deepseek',
    'qwen',
    'moonshot',
    'minimax',
    'siliconflow',
    'volcengine',
    'xai',
    'together',
  ];
  return (
    allowed.includes(s as ModelProvider) ? s : 'openai_compatible'
  ) as ModelProvider;
}

/**
 * 用显式配置覆盖提供方的能力预设。`thinkingOffValue` 省略时沿用预设，传入 `null` 时清空。
 * 端点参数 `parameters` 由路由器按模型校验后加载。
 */
export function mergeCapability(
  partial: Partial<ModelCapability> & {
    /** 用于选择基础预设，省略时使用 `openai_compatible`。 */
    provider?: string;
  },
): ModelCapability {
  const provider = parseProvider(partial.provider);
  const base = capabilityPresetFor(provider);
  return {
    provider,
    supportToolCalling: partial.supportToolCalling ?? base.supportToolCalling,
    supportsThinking: partial.supportsThinking ?? base.supportsThinking,
    supportsDisableThinking:
      partial.supportsDisableThinking ?? base.supportsDisableThinking,
    thinkingControl:
      (partial.thinkingControl as ThinkingControl) ?? base.thinkingControl,
    thinkingOffValue:
      partial.thinkingOffValue !== undefined
        ? partial.thinkingOffValue
        : base.thinkingOffValue,
    defaultThinking:
      (partial.defaultThinking as DefaultThinking) ?? base.defaultThinking,
  };
}

/** 从数据库记录还原提供方和思考配置。两个能力标志仅在存储值为数字 1 时为真。 */
export function capabilityFromRow(row: {
  /** 存储的提供方标识，缺失时按 OpenAI 兼容端点处理。 */
  provider?: string | null;
  /** 是否支持思考的整数标志，缺失时按不支持处理。 */
  supportsThinking?: number | null;
  /** 是否支持关闭思考的整数标志，缺失时按不支持处理。 */
  supportsDisableThinking?: number | null;
  /** 已保存的思考控制方式，缺失或为空串时沿用提供方预设。 */
  thinkingControl?: string | null;
  /** 已保存的关闭参数值，数据库中的 `null` 会覆盖预设值。 */
  thinkingOffValue?: string | null;
  /** 已保存的默认思考偏好，缺失或为空串时沿用提供方预设。 */
  defaultThinking?: string | null;
}): ModelCapability {
  return mergeCapability({
    provider: (row.provider as ModelProvider) ?? 'openai_compatible',
    supportsThinking: row.supportsThinking === 1,
    supportsDisableThinking: row.supportsDisableThinking === 1,
    thinkingControl: (row.thinkingControl as ThinkingControl) || undefined,
    thinkingOffValue: row.thinkingOffValue,
    defaultThinking: (row.defaultThinking as DefaultThinking) || undefined,
  });
}
