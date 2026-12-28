import { expect, test } from 'bun:test';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { formatUserModelContent } from '../src/agent/utils/user-message-formatter';
import type { AgentMessage } from '../src/agent/run/state';
import { t } from '../src/i18n/locale';

const message: AgentMessage = { id: 'm1', role: 'user', content: '  请查看  ', createdAt: 0 };

test('无附件时保留原文，禁用图片时仅追加文件和图片说明', () => {
  expect(formatUserModelContent(message, true)).toBe(message.content);
  expect(formatUserModelContent({
    ...message,
    attachments: [
      { kind: 'file', name: 'a.txt', path: '/docs/a.txt' },
      { kind: 'image', name: 'b.jpg', path: '/pics/b.jpg' },
    ],
  }, false)).toBe('请查看\n\n[Attached file: a.txt (/docs/a.txt)]\n\n[Attached image: b.jpg (/pics/b.jpg)]');
});

test('仅有图片时补充本地化提示，按原顺序传递远程链接和 Data URI', () => {
  const remote = 'https://example.com/photo.jpg';
  const data = 'data:image/png;base64,iVBORw==';
  expect(formatUserModelContent({
    ...message,
    content: '',
    attachments: [
      { kind: 'image', name: 'photo.jpg', uri: ` ${remote} ` },
      { kind: 'image', name: 'icon.png', uri: data },
    ],
  }, true)).toEqual([
    { type: 'text', text: t('agent.uploadedImage') },
    { type: 'image_url', image_url: { url: remote } },
    { type: 'image_url', image_url: { url: data } },
  ]);
});

test('无效图片不占用四张图片的限额，超出的图片仅保留说明', () => {
  const urls = [1, 2, 3, 4, 5].map((n) => `https://example.com/${n}.png`);
  expect(formatUserModelContent({
    ...message,
    attachments: [
      { kind: 'image', name: 'empty.png' },
      ...urls.map((uri, i) => ({ kind: 'image' as const, name: `${i + 1}.png`, uri })),
    ],
  }, true)).toEqual([
    { type: 'text', text: '请查看\n\n[Attached image: empty.png (missing path)]\n\n[Attached image: 5.png]' },
    ...urls.slice(0, 4).map((url) => ({ type: 'image_url' as const, image_url: { url } })),
  ]);
});

test('解码本地图片 URI 并推断 MIME，无法使用的本地图片降级为具体说明', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zora-formatter-'));
  const photo = path.join(dir, 'my photo.JPG');
  const missing = path.join(dir, 'absent.jpg');
  const invalid = path.join(photo, 'nested.jpg');
  try {
    fs.writeFileSync(photo, Buffer.from([0xff, 0xd8, 0xff]));
    expect(formatUserModelContent({
      ...message,
      attachments: [
        { kind: 'image', name: 'photo', uri: pathToFileURL(photo).href },
        { kind: 'image', name: 'original', path: photo, mime: 'image/pjpeg' },
      ],
    }, true)).toEqual([
      { type: 'text', text: '请查看' },
      { type: 'image_url', image_url: { url: 'data:image/jpeg;base64,/9j/' } },
      { type: 'image_url', image_url: { url: 'data:image/pjpeg;base64,/9j/' } },
    ]);

    fs.truncateSync(photo, 10 * 1024 * 1024 + 1);
    expect(formatUserModelContent({
      ...message,
      attachments: [
        { kind: 'image', name: 'absent.jpg', path: missing },
        { kind: 'image', name: 'nested.jpg', path: invalid },
        { kind: 'image', name: 'folder', path: dir },
        { kind: 'image', name: 'photo', path: photo },
      ],
    }, true)).toBe([
      '请查看',
      `[Attached image: absent.jpg (file not found: ${missing})]`,
      `[Attached image: nested.jpg (file not found: ${invalid})]`,
      '[Attached image: folder (not a file)]',
      '[Attached image: photo (exceeds 10MB limit)]',
    ].join('\n\n'));
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
