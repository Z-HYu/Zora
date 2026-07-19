/// 右侧辅助栏（代码片段 / 帮助占位）。
///
/// # 本文件包含
/// - 与当前 run 弱相关的静态帮助内容、复制代码
///
/// # 未来扩展
/// - 绑定选中 run 的 tool 输入/输出预览（数据从 RunViewModel 注入）
/// - 上下文文档 / skill 资源浏览器
/// - 保持为壳层 panel，重业务 UI 仍归 features
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class RightSidebar extends StatelessWidget {
  final VoidCallback onClose;

  const RightSidebar({
    super.key,
    required this.onClose,
  });

  void _copyToClipboard(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ShadToaster.of(context).show(
      ShadToast(description: Text('已复制代码段: $label')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final sidebarBg = theme.colorScheme.card;
    final headerTextColor = theme.colorScheme.foreground;
    final normalTextColor = theme.colorScheme.mutedForeground;

    return Container(
      color: sidebarBg,
      child: SingleChildScrollView(
        child: Container(
          width: 280,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: theme.colorScheme.primary,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'FLUTTER 映射代码指南',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: headerTextColor,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right, size: 16),
                    onPressed: onClose,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const Divider(height: 24),
              Text(
                '根据您的重构调整，以下是直接在 Flutter 中实现 “树状折叠项目侧边栏 + 内置终端” 的 shadcn_ui 经典代码：',
                style: TextStyle(
                  fontSize: 11,
                  color: normalTextColor,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),

              // Code snippet 1: Folder Tree
              _buildCodeSnippetSection(
                context,
                title: '1. 折叠树组件 (Folder tree)',
                code: _folderTreeCode,
                label: 'Flutter Folders',
              ),
              const SizedBox(height: 24),

              // Code snippet 2: Tabs selector
              _buildCodeSnippetSection(
                context,
                title: '2. 设置多选项卡 (Tabs)',
                code: _tabsCode,
                label: 'Flutter Tabs',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCodeSnippetSection(
    BuildContext context, {
    required String title,
    required String code,
    required String label,
  }) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.copy, size: 12, color: Colors.grey),
              onPressed: () => _copyToClipboard(context, code, label),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.muted,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: theme.colorScheme.border),
          ),
          child: Text(
            code,
            style: TextStyle(
              fontFamily: 'SF Mono',
              fontFamilyFallback: const ['SF Pro Text', 'PingFang SC', 'Microsoft YaHei'],
              fontSize: 10,
              color: theme.colorScheme.foreground,
            ),
          ),
        ),
      ],
    );
  }
}

// Code snippets values
const _folderTreeCode = '''Widget buildFolderTree(BuildContext folderData) {
  return ShadcnAccordion(
    initialValue: 'folder_zora',
    items: [
      ShadcnAccordionItem(
        value: 'folder_zora',
        trigger: Row(
          children: [
            Icon(LucideIcons.folderOpen, size: 14),
            SizedBox(width: 8),
            Text("Zora 核心线程"),
          ],
        ),
        content: Column(
          children: [
            ShadcnButton.ghost(
              size: ShadcnButtonSize.sm,
              onPressed: () => loadTask("task_001"),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Parent Run for Events"),
                  Text("2分钟前", style: TextStyle(fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}''';

const _tabsCode = '''Widget buildSettingsTabs() {
  return ShadcnTabs(
    defaultValue: 'general',
    tabs: [
      ShadcnTab(
        value: 'general',
        content: buildGeneralSettings(),
      ),
      ShadcnTab(
        value: 'devices',
        content: buildDevicesList(),
      ),
      ShadcnTab(
        value: 'models',
        content: buildModelsSelector(),
      ),
    ],
  );
}''';
