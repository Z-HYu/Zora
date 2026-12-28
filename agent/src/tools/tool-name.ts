/** 注册名直接用作模型函数名，各段统一用单个下划线分隔。 */
export function isToolName(name: string): boolean {
  return name.length <= 64 && /^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$/.test(name);
}

const legacyNames = new Set([
  'file.read', 'file.write', 'shell.run', 'screen.capture', 'image.generate',
  'memory.search', 'memory.write', 'memory.delete',
  'zora.status', 'zora.history.preview', 'zora.history.delete',
]);

/** 只转换旧版内置工具名，避免把未知权限项误映射到新工具。 */
export function normalizeLegacyToolName(name: string): string {
  return legacyNames.has(name) ? name.replaceAll('.', '_') : name;
}

/** 兼容新旧名称同时出现的权限列表。 */
export function normalizeToolNames(names: string[]): string[] {
  return [...new Set(names.map(normalizeLegacyToolName))];
}
