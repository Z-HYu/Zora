import { t } from '../../i18n/locale';
import type { RequestStyle } from '../adapters/request-style';

/** 按行解码厂商返回的 SSE 或 NDJSON，保留跨网络分块的字符和没有末尾换行的最后一帧。 */
export async function* streamPayloads(
  response: Response,
  style: RequestStyle,
): AsyncGenerator<Record<string, unknown> | '[DONE]'> {
  const reader = response.body?.getReader();
  if (!reader) throw new Error(t('model.noBody'));
  const decoder = new TextDecoder();
  let buffer = '';
  try {
    while (true) {
      const { value, done } = await reader.read();
      buffer += decoder.decode(value, { stream: !done });
      const lines = buffer.split('\n');
      buffer = done ? '' : lines.pop()!;
      for (const line of lines) {
        let payload = line.trim();
        if (style !== 'ollama_native') {
          if (!payload.startsWith('data:')) continue;
          payload = payload.slice(5).trim();
        }
        if (!payload) continue;
        if (payload === '[DONE]') {
          yield payload;
          return;
        }

        let data: unknown;
        try {
          data = JSON.parse(payload);
        } catch {
          // 不跳过损坏的参数分片，否则剩余片段可能恰好组成另一个有效请求。
          throw new Error(t('model.invalidResponse', 'JSON'));
        }
        if (!data || typeof data !== 'object' || Array.isArray(data)) {
          throw new Error(t('model.invalidResponse', 'JSON'));
        }
        const frame = data as Record<string, unknown>;
        if (frame['error'] || frame['type'] === 'error') {
          const error = frame['error'];
          const message = typeof error === 'object' && error && 'message' in error ? error.message : error;
          throw new Error(typeof message === 'string' && message ? message : t('agent.modelFailed'));
        }
        yield frame;
      }
      if (done) return;
    }
  } finally {
    await reader.cancel().catch(() => {});
    reader.releaseLock();
  }
}
