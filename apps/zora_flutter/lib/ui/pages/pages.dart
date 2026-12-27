/// 轻量静态页面集合（非 feature 状态页）。
///
/// # 本文件包含
/// - [WelcomeHomeConsole]：无选中 run 时的欢迎区与建议 prompt
///
/// # 未来扩展
/// - 更多「无状态」落地页可放此文件或拆 `ui/pages/`
/// - 有 ViewModel 的页面请建 `features/<name>/`，不要继续堆进本文件
/// - 建议词配置化：从 JSON / Remote Config 注入
library;

import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 欢迎主页控制台（无选中 run 时展示）。
class WelcomeHomeConsole extends StatelessWidget {
  final ValueChanged<String> onSuggestionClick;

  const WelcomeHomeConsole({super.key, required this.onSuggestionClick});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final headingColor = theme.colorScheme.foreground;
    final subtitleColor = theme.colorScheme.mutedForeground;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Sparkles container with subtle pulse/shadow effect
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Icon(
                Icons.auto_awesome_outlined,
                color: theme.colorScheme.primary,
                size: 28,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              context.l10n.appWelcomeTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: headingColor,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Text(
                context.l10n.appWelcomeHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: subtitleColor,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 36),

            // Quick suggestion action cards
            Container(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                children: [
                  _buildSuggestionCard(
                    context,
                    title: context.l10n.appCleanupTitle,
                    prompt: context.l10n.appCleanupPrompt,
                    color: Colors.amber,
                  ),
                  const SizedBox(height: 12),
                  _buildSuggestionCard(
                    context,
                    title: context.l10n.appModelTitle,
                    prompt: context.l10n.appModelPrompt,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionCard(
    BuildContext context, {
    required String title,
    required String prompt,
    required Color color,
  }) {
    final theme = ShadTheme.of(context);
    final cardBg = theme.colorScheme.card;
    final cardBorder = theme.colorScheme.border;
    final titleTextColor = color;
    final bodyTextColor = theme.colorScheme.mutedForeground;

    return InkWell(
      onTap: () => onSuggestionClick(prompt),
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cardBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: titleTextColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    prompt,
                    style: TextStyle(fontSize: 11, color: bodyTextColor),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: theme.colorScheme.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }
}
