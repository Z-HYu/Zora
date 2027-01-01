/** 只修改路径，保留自定义网关的查询参数，避免把接口后缀拼到参数值里。 */
function splitEndpoint(endpoint: string) {
  const url = endpoint.trim().split('#', 1)[0]!;
  const index = url.indexOf('?');
  const base = (index < 0 ? url : url.slice(0, index)).replace(/\/+$/, '');
  return { base, query: index < 0 ? '' : url.slice(index) };
}

/** 统一地址末尾的斜杠，保留配置中用于区分端点的参数。 */
export function normalizeEndpoint(endpoint: string): string {
  const { base, query } = splitEndpoint(endpoint);
  return base + query;
}

/** 为兼容网关补全 Chat Completions 路径。 */
export function buildOpenAIChatUrl(endpoint: string): string {
  const { base, query } = splitEndpoint(endpoint);
  const path = /\/chat\/completions$/i.test(base) ? base : `${base}/chat/completions`;
  return path + query;
}

/** 对完整地址、版本根路径和厂商网关分别补全 Messages 路径。 */
export function buildAnthropicMessagesUrl(endpoint: string): string {
  const { base, query } = splitEndpoint(endpoint);
  if (/\/messages$/i.test(base)) return base + query;
  const version = /\/v\d+$/i.test(base) ? base : `${base}/v1`;
  return `${version}/messages${query}`;
}

/** Gemini 原生接口使用流式生成方法，并明确要求以 SSE 返回。 */
export function buildGeminiNativeStreamUrl(endpoint: string, modelId: string): string {
  const { base, query } = splitEndpoint(endpoint);
  const path = base.replace(/:(?:streamGenerateContent|generateContent)$/i, '');
  const version = /\/v\d+(?:beta|alpha)?$/i.test(path) ? path : `${path}/v1beta`;
  const model = /\/models\/[^/]+$/i.test(path) ? path : `${version}/models/${encodeURIComponent(modelId)}`;
  const params = new URLSearchParams(query);
  params.set('alt', 'sse');
  return `${model}:streamGenerateContent?${params}`;
}

/** Ollama 原生端点接受主机、API 根路径和完整聊天路径。 */
export function buildOllamaNativeChatUrl(endpoint: string): string {
  const { base, query } = splitEndpoint(endpoint);
  if (/\/api\/chat$/i.test(base)) return base + query;
  const api = /\/api$/i.test(base) ? base : `${base}/api`;
  return `${api}/chat${query}`;
}
