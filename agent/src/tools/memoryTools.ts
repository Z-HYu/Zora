import { t } from '../i18n/locale';
import type { Tool } from './types';
import { throwIfAborted } from './types';
import { auditRepository } from '../database/repository';
import { memoryStore } from '../memory/store';
import type { MemoryKind, PrivacyClass } from '../memory/types';

export class MemorySearchTool implements Tool {
  readonly executionMode = 'parallel' as const;
  name = 'memory_search';
  get description() { return t('tool.memory.search'); }
  risk: 'low' = 'low';
  get inputSchema() {
    return {
      type: 'object',
      properties: {
        text: { type: 'string', description: t('argument.memoryQuery') },
        kinds: {
          type: 'array',
          items: { type: 'string', enum: ['fact', 'preference', 'episode', 'chunk', 'note'] },
        },
        limit: { type: 'number', description: t('argument.memoryLimit') },
      },
      required: ['text'],
    };
  }

  async execute(input: any, signal?: AbortSignal): Promise<any> {
    throwIfAborted(signal);
    const text = typeof input?.text === 'string' ? input.text : String(input?.query ?? '');
    const kinds = Array.isArray(input?.kinds)
      ? (input.kinds.filter((k: unknown): k is MemoryKind => typeof k === 'string'))
      : undefined;
    const limit = typeof input?.limit === 'number' ? input.limit : 5;
    const hits = memoryStore.search({ text, kinds, limit, includeSensitive: false });
    auditRepository.addAuditEvent(undefined, 'agent', 'memory.searched', {
      query: text,
      count: hits.length,
    });
    return {
      query: text,
      count: hits.length,
      hits: hits.map((h) => ({
        id: h.item.id,
        kind: h.item.kind,
        score: h.score,
        snippet: h.snippet,
        pinned: h.item.pinned,
        updatedAt: h.item.updatedAt,
      })),
    };
  }
}

export class MemoryWriteTool implements Tool {
  name = 'memory_write';
  get description() { return t('tool.memory.write'); }
  risk: 'medium' = 'medium';
  get inputSchema() {
    return {
      type: 'object',
      properties: {
        kind: { type: 'string', enum: ['fact', 'preference', 'note', 'episode'] },
        content: { type: 'string', description: t('argument.memoryContent') },
        summary: { type: 'string', description: t('argument.memorySummary') },
        tags: { type: 'array', items: { type: 'string' } },
        pinned: { type: 'boolean' },
        privacyClass: { type: 'string', enum: ['public', 'private', 'secret'] },
      },
      required: ['content'],
    };
  }

  async execute(input: any, signal?: AbortSignal): Promise<any> {
    throwIfAborted(signal);
    const kind = (typeof input?.kind === 'string' ? input.kind : 'fact') as MemoryKind;
    const content = typeof input?.content === 'string' ? input.content : '';
    const summary = typeof input?.summary === 'string' ? input.summary : undefined;
    const tags = Array.isArray(input?.tags)
      ? input.tags.filter((t: unknown): t is string => typeof t === 'string')
      : undefined;
    const privacyClass = (typeof input?.privacyClass === 'string'
      ? input.privacyClass
      : 'private') as PrivacyClass;

    const { item, deduplicated } = memoryStore.write({
      kind,
      content,
      summary,
      source: 'agent',
      pinned: input?.pinned === true,
      privacyClass,
      metadata: tags ? { tags } : {},
    });
    auditRepository.addAuditEvent(undefined, 'agent', 'memory.written', {
      id: item.id,
      kind: item.kind,
      deduplicated,
    });
    return {
      ok: true,
      id: item.id,
      kind: item.kind,
      deduplicated,
    };
  }
}

export class MemoryDeleteTool implements Tool {
  name = 'memory_delete';
  get description() { return t('tool.memory.delete'); }
  risk: 'medium' = 'medium';
  get inputSchema() {
    return {
      type: 'object',
      properties: {
        id: { type: 'string', description: t('argument.memoryId') },
      },
      required: ['id'],
    };
  }

  async execute(input: any, signal?: AbortSignal): Promise<any> {
    throwIfAborted(signal);
    const id = typeof input?.id === 'string' ? input.id : '';
    const deleted = id ? memoryStore.softDelete(id) : false;
    if (deleted) {
      auditRepository.addAuditEvent(undefined, 'agent', 'memory.deleted', { id });
    }
    return { ok: deleted, id };
  }
}
