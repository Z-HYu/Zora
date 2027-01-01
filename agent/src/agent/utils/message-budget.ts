import type { ModelMessage } from '../../models/types';
import { estimateMessagesTokens, estimateTokens, truncateTextToTokens } from '../context/compactor';

/** 先为工具输出正文保留空间，避免标题、产物地址和分页游标占满预算。 */
function truncateToolResultPreservingBody(content: string, maxTokens: number): string {
  if (4 + estimateTokens(content) <= maxTokens) return content;
  const lines = content.split('\n');
  const headerLines: string[] = [];
  let bodyStart = 0;
  while (
    bodyStart < lines.length &&
    bodyStart < 4 &&
    /^(?:\[(?:tool_result|source|tool_output_offloaded)\b|(?:path|charOffset|startLine|exitCode|hits)=)/.test(
      lines[bodyStart]!,
    )
  ) {
    headerLines.push(lines[bodyStart]!);
    bodyStart += 1;
  }

  let bodyEnd = lines.length;
  let footerLine = '';
  if (
    bodyEnd > bodyStart &&
    /^(?:…\(truncated|\(Note:\s*reading\b)/.test(lines[bodyEnd - 1] ?? '')
  ) {
    footerLine = lines[bodyEnd - 1]!;
    bodyEnd -= 1;
  }

  const body = lines.slice(bodyStart, bodyEnd).join('\n');
  if (!body.trim()) {
    return truncateTextToTokens(content, maxTokens);
  }

  const headerBudget = Math.max(16, Math.floor(maxTokens * 0.38));
  let headerStr = headerLines.join('\n');
  if (headerStr && estimateTokens(headerStr) > headerBudget) {
    headerStr = truncateTextToTokens(headerStr, headerBudget);
  }

  const includeFooter = Boolean(footerLine && maxTokens >= 96);
  const metaParts = [headerStr, includeFooter ? footerLine : ''].filter(Boolean);
  const metaTokens = metaParts.length > 0 ? estimateTokens(metaParts.join('\n')) + 6 : 4;
  const bodyBudget = Math.max(24, maxTokens - metaTokens);
  let trimmedBody = truncateTextToTokens(body, bodyBudget);

  let assembled = [headerStr, trimmedBody, includeFooter ? footerLine : '']
    .filter(Boolean)
    .join('\n');
  if (4 + estimateTokens(assembled) > maxTokens) {
    trimmedBody = truncateTextToTokens(
      body,
      Math.max(12, maxTokens - metaTokens - (4 + estimateTokens(assembled) - maxTokens)),
    );
    assembled = [headerStr, trimmedBody].filter(Boolean).join('\n');
  }
  return assembled;
}

/** 按历史顺序移除未受保护的消息，工具调用和紧随其后的全部结果一并移除。 */
export function dropUnprotectedMessages(
  conversationMessages: ModelMessage[],
  budgetTokens: number,
  protectedMsgs: Set<ModelMessage>,
  toolBatches: Map<ModelMessage, ModelMessage[]>,
): void {
  while (
    conversationMessages.length > 1 &&
    estimateMessagesTokens(conversationMessages) > budgetTokens
  ) {
    const dropIdx = conversationMessages.findIndex((m) => !protectedMsgs.has(m));
    if (dropIdx < 0) break;
    const batch = toolBatches.get(conversationMessages[dropIdx]!);
    conversationMessages.splice(dropIdx, 1 + (batch?.length ?? 0));
  }
}

/** 在剩余 token 预算内原地裁剪消息正文，优先保留最新用户输入和工具结果。 */
export function fitProtectedMessagesToBudget(
  conversationMessages: ModelMessage[],
  budgetTokens: number,
  latestResults: readonly ModelMessage[],
  latestUserMsg?: ModelMessage | null,
  summaryMsg?: ModelMessage | null,
): void {
  let total = estimateMessagesTokens(conversationMessages);
  if (total <= budgetTokens) return;

  // 先裁剪摘要，再处理其他历史消息、最新工具结果，最后才裁剪最新用户输入。
  const ranked = conversationMessages
    .map((m, idx) => ({ idx, tokens: estimateMessagesTokens([m]) }))
    .sort((a, b) => {
      const priority = (idx: number) => {
        const m = conversationMessages[idx];
        if (m === latestUserMsg) return 3;
        if (m && latestResults.includes(m)) return 2;
        if (m === summaryMsg) return 0;
        return 1;
      };
      return priority(a.idx) - priority(b.idx) || b.tokens - a.tokens;
    });

  for (const entry of ranked) {
    if (total <= budgetTokens) break;
    const msg = conversationMessages[entry.idx]!;
    const overflow = total - budgetTokens;
    const isResult = latestResults.includes(msg);
    const minimum = isResult ? 128 : 32;
    if (typeof msg.content === 'string') {
      // 调用参数和签名必须完整回传，只能从可见正文中扣减超出部分。
      const targetMsgTokens = Math.max(minimum, 4 + estimateTokens(msg.content) - overflow);
      msg.content =
        isResult
          ? truncateToolResultPreservingBody(msg.content, targetMsgTokens)
          : truncateTextToTokens(msg.content, targetMsgTokens);
    } else if (Array.isArray(msg.content)) {
      const nonTextTokens = estimateMessagesTokens([
        { role: msg.role, content: msg.content.filter((p) => p.type !== 'text') },
      ]);
      const textBudget = Math.max(minimum, entry.tokens - overflow - nonTextTokens);
      msg.content = msg.content.map((p) =>
        p.type === 'text' ? { ...p, text: truncateTextToTokens(p.text, textBudget) } : p,
      );
    } else {
      continue;
    }
    total = estimateMessagesTokens(conversationMessages);
  }

  // 窗口过小时，允许同一批次的每个结果低于首轮保留的 128 个 token。
  for (const result of latestResults) {
    if (total <= budgetTokens) break;
    if (typeof result.content !== 'string') continue;
    const overflow = total - budgetTokens;
    const curTokens = estimateMessagesTokens([result]);
    const tightTarget = Math.max(48, curTokens - overflow);
    if (tightTarget < curTokens) {
      result.content = truncateToolResultPreservingBody(result.content, tightTarget);
      total = estimateMessagesTokens(conversationMessages);
    }
  }
}
