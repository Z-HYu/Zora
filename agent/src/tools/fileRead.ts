import { t } from '../i18n/locale';
import { throwIfAborted, type Tool } from './types';
import fs from 'fs';
import { resolveWorkspacePath } from '../host';
import { isArtifactPath, resolveArtifactPath } from '../artifacts';

const MAX_READ_LIMIT = 500;
const MAX_CHAR_LIMIT = 8000;

export interface FileReadResult {
  content: string;
  totalLines: number;
  totalChars: number;
  startLine: number;
  endLine: number;
  hasMore: boolean;
  charOffset?: number;
  charEnd?: number;
}

export class FileReadTool implements Tool {
  readonly executionMode = 'parallel' as const;
  name = 'file_read';
  get description() { return t('tool.file.read'); }
  risk = 'low' as const;
  get inputSchema() {
    return {
      type: 'object',
      properties: {
        path: {
          type: 'string',
          description: t('argument.readPath'),
        },
        offset: {
          type: 'number',
          description: t('argument.offset'),
        },
        limit: {
          type: 'number',
          description: t('argument.lineLimit'),
        },
        charOffset: {
          type: 'number',
          description: t('argument.charOffset'),
        },
        charLimit: {
          type: 'number',
          description: t('argument.charLimit'),
        },
      },
      required: ['path'],
    };
  }

  async execute(
    input: {
      path: string;
      offset?: number;
      limit?: number;
      charOffset?: number;
      charLimit?: number;
    },
    signal?: AbortSignal,
  ): Promise<FileReadResult> {
    throwIfAborted(signal);
    if (typeof input?.path !== 'string' || !input.path.trim()) throw new Error(t('tool.invalidArgument', 'path'));
    const targetPath = isArtifactPath(input.path)
      ? resolveArtifactPath(input.path)
      : resolveWorkspacePath(input.path);

    if (!fs.existsSync(targetPath)) {
      throw new Error(t('tool.fileMissing', input.path));
    }

    const file = Bun.file(targetPath);
    const fullText = await file.text();
    const totalChars = fullText.length;
    const lines = totalChars === 0 ? [] : fullText.split('\n');
    const totalLines = lines.length;

    if (input.charOffset !== undefined || input.charLimit !== undefined) {
      const isHighSurrogate = (code: number) => code >= 0xd800 && code <= 0xdbff;
      const isLowSurrogate = (code: number) => code >= 0xdc00 && code <= 0xdfff;

      let charOffset = Math.max(0, Math.floor(input.charOffset ?? 0));
      if (
        charOffset > 0 &&
        charOffset < totalChars &&
        isLowSurrogate(fullText.charCodeAt(charOffset)) &&
        isHighSurrogate(fullText.charCodeAt(charOffset - 1))
      ) {
        charOffset -= 1;
      }

      const clampedCharLimit =
        input.charLimit === undefined
          ? 3000
          : Math.min(MAX_CHAR_LIMIT, Math.max(1, Math.floor(input.charLimit)));

      if (totalChars === 0 || charOffset >= totalChars) {
        return {
          content: '',
          totalLines,
          totalChars,
          startLine: totalLines,
          endLine: totalLines,
          hasMore: false,
          charOffset,
          charEnd: totalChars,
        };
      }

      let charEnd = Math.min(totalChars, charOffset + clampedCharLimit);
      if (
        charEnd < totalChars &&
        charEnd > charOffset &&
        isHighSurrogate(fullText.charCodeAt(charEnd - 1)) &&
        isLowSurrogate(fullText.charCodeAt(charEnd))
      ) {
        if (charEnd - 1 > charOffset) {
          charEnd -= 1;
        } else {
          charEnd += 1;
        }
      }

      const slice = fullText.slice(charOffset, charEnd);
      const startLine = fullText.slice(0, charOffset).split('\n').length;
      const endLine = startLine + slice.split('\n').length - 1;

      return {
        content: slice,
        totalLines,
        totalChars,
        startLine,
        endLine,
        hasMore: charEnd < totalChars,
        charOffset,
        charEnd,
      };
    }

    if (input.offset === undefined && input.limit === undefined) {
      return {
        content: fullText,
        totalLines,
        totalChars,
        startLine: totalLines === 0 ? 0 : 1,
        endLine: totalLines,
        hasMore: false,
      };
    }

    const startLine = Math.max(1, Math.floor(input.offset ?? 1));
    const clampedLimit =
      input.limit === undefined
        ? MAX_READ_LIMIT
        : Math.min(MAX_READ_LIMIT, Math.max(1, Math.floor(input.limit)));

    if (totalLines === 0 || startLine > totalLines) {
      return {
        content: '',
        totalLines,
        totalChars,
        startLine: totalLines === 0 ? 0 : startLine,
        endLine: totalLines,
        hasMore: false,
      };
    }

    const startIdx = startLine - 1;
    const slice = lines.slice(startIdx, startIdx + clampedLimit);
    const endLine = startIdx + slice.length;

    return {
      content: slice.join('\n'),
      totalLines,
      totalChars,
      startLine,
      endLine,
      hasMore: endLine < totalLines,
    };
  }
}
