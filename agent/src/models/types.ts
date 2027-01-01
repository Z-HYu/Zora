import type { InferencePolicy } from './policy';

/** 模型消息中的文本或图片片段。 */
export type ContentPart =
  | { type: 'text'; text: string }
  | { type: 'image_url'; image_url: { url: string } };

/** 提供给模型的消息。原生调用和工具结果保留结构化信息，直到请求编码阶段。 */
export type ModelMessage = {
  /** 消息的原始角色，由适配器转换为厂商协议中的角色。 */
  role: 'user' | 'assistant' | 'system';
  /** 纯文本或按展示顺序排列的多模态内容。 */
  content: string | ContentPart[];
  /** 助手一次回复中声明的原生调用，后续工具结果按此顺序一一对应。 */
  toolCalls?: readonly ModelToolCall[];
} | ModelToolResult;

/** 与助手发出的原生调用配对的工具结果。 */
export interface ModelToolResult {
  /** 原生工具结果角色，适配器会按协议转换。 */
  role: 'tool';
  /** 与模型调用条目使用同一个标识。 */
  toolCallId: string;
  /** 厂商协议通过名称关联时使用的注册名。 */
  name: string;
  /** 工具执行的终态。 */
  status: 'completed' | 'failed' | 'denied';
  /** 已按模型窗口裁剪的结果正文。 */
  content: string;
}

/** 本次请求允许模型使用的工具声明，不包含执行函数或审批策略。 */
export interface ModelToolDefinition {
  /** 在工具注册表中唯一的名称。 */
  name: string;
  /** 供模型判断用途的说明。 */
  description: string;
  /** 工具参数的 JSON Schema。 */
  inputSchema: Record<string, unknown>;
}

/** 发往后端的一次推理请求，工具及消息都已按当前任务策略筛选。 */
export interface ModelRequest {
  /** 本轮选用的模型标识。 */
  model: string;
  /** 已按上下文预算裁剪的有序消息。 */
  messages: ModelMessage[];
  /** 采样温度，受模型支持的参数范围限制。 */
  temperature?: number;
  /** 是否请求流式响应。 */
  stream?: boolean;
  /** 用于暂停、取消及中断模型请求。 */
  signal?: AbortSignal;
  /** 当前任务的工具范围与思考策略。 */
  policy?: InferencePolicy;
  /** 接收适配器实际采用的控制参数，不包含凭据或消息内容。 */
  onParameters?: (fields: Record<string, unknown>) => void;
  /** 本次请求的原生工具定义。使用提示词协议或本轮无可用工具时省略。 */
  tools?: readonly ModelToolDefinition[];
}

/** 模型适配器已合并的单次工具调用。执行权限由运行时再次校验。 */
export interface ModelToolCall {
  /** 提供方的调用标识，运行时会另行分配本地 ID。 */
  id?: string;
  /** 模型请求调用的工具注册名。 */
  name: string;
  /** 完整参数，原生流中的 JSON 分片由模型适配器先行解码。 */
  arguments: unknown;
  /** 发出调用的本地模型端点 ID，仅用于限制历史回传范围。 */
  sourceModelId?: string;
  /** 调用时的端点配置指纹，防止编辑原有配置后向新模型回传私有信息。 */
  sourceModelKey?: string;
  /** Gemini 返回的原始签名，回传给发起调用的模型。 */
  thoughtSignature?: string;
  /** 兼容接口要求同轮回传的推理内容，仅首个调用持有。 */
  reasoningContent?: string;
  /** Anthropic 返回的签名或加密思考块，由首个调用持有，按原始顺序回传。 */
  thinkingBlocks?: Record<string, unknown>[];
}

/** 后端返回的正文、推理增量、完整工具调用或结束事件。 */
export interface ModelStreamEvent {
  /** 追加到助手可见正文的文本片段。 */
  text?: string;
  /** 独立的推理增量，用于发布 `reasoning.message.delta`。 */
  reasoning?: string;
  /** 一次回复中的全部原生调用，按声明顺序整批校验通过后只发出一次。 */
  toolCalls?: readonly ModelToolCall[];
  /** 兼容只返回单次调用的旧后端，不能与同一事件的 toolCalls 并用。 */
  toolCall?: ModelToolCall;
  /** 当前推理是否结束，失败时同时携带错误信息。 */
  done: boolean;
  /** 请求或解析失败的原因。 */
  error?: string;
}

/** 单个可调用的推理后端，每次请求独立消费输出流。 */
export interface ModelBackend {
  /** 运行时使用的本地端点标识。 */
  id: string;
  /** 展示给用户的端点名称。 */
  name: string;
  /** 本地模拟后端或实际请求适配器。 */
  type: 'mock' | 'openai-compatible';
  /** 标识允许复用原生调用的地址、模型和协议。本地模拟后端可省略。 */
  readonly toolHistoryKey?: string;
  /** 仅当后端能从末条助手消息续写并只返回新增内容时为真。 */
  readonly supportsAssistantPrefill?: boolean;
  /** 发起推理并依次返回增量和结束事件，每次调用独立解析。 */
  generateStream(request: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown>;
}
