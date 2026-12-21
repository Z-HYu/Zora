import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'skill_controls.dart';
import 'skill_detail_body.dart';
import 'skill_models.dart';
import 'skills_view_model.dart';

Future<void> showSkillDetails(
  BuildContext context,
  SkillsViewModel vm,
  SkillSummary skill, {
  ValueChanged<SkillChoice>? onUseSkill,
}) async {
  final theme = ShadTheme.of(context, listen: false);
  final barrier = theme.brightness == Brightness.dark
      ? Colors.black54
      : theme.colorScheme.foreground.withValues(alpha: .35);
  vm.selectSkill(skill.id);
  try {
    final choice = await showDialog<SkillChoice>(
      context: context,
      barrierColor: barrier,
      builder: (_) => BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
        child: ListenableBuilder(
          listenable: vm,
          builder: (_, _) => _SkillDialog(vm, onUseSkill != null),
        ),
      ),
    );
    if (choice != null && context.mounted) onUseSkill?.call(choice);
  } finally {
    vm.closeDetails();
  }
}

class _SkillDialog extends StatelessWidget {
  const _SkillDialog(this.vm, this.hasComposer);
  final SkillsViewModel vm;
  final bool hasComposer;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final skill = vm.inspected;
    final detail = vm.detail;
    final issue = detail?.issue.isNotEmpty == true
        ? detail!.issue
        : skill?.issue ?? '';
    final small = MediaQuery.sizeOf(context).width < 480;
    final inset = small ? 16.0 : 24.0;
    final surface = theme.brightness == Brightness.dark
        ? colors.muted
        : colors.secondary;
    return Dialog(
      backgroundColor: colors.card,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shadowColor: Colors.black38,
      insetPadding: EdgeInsets.all(small ? 12 : 24),
      constraints: const BoxConstraints(maxWidth: 600),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.border),
        borderRadius: BorderRadius.circular(24),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: colors.foreground, fontSize: 13, height: 1.5),
        child: LayoutBuilder(
          builder: (context, box) {
            final header = _Header(
              skill: skill,
              inset: inset,
              showToggle: vm.canManage,
              onToggle:
                  skill != null && !vm.busy && (issue.isEmpty || skill.enabled)
                  ? (value) => vm.toggleSkill(skill.id, value)
                  : null,
            );
            final body = skill == null
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('该技能已移除'),
                  )
                : SkillDetailBody(
                    vm: vm,
                    skill: skill,
                    issue: issue,
                    inset: inset,
                    surface: surface,
                  );
            final footer = _Footer(
              inset: inset,
              surface: surface,
              caption: skill == null || detail == null
                  ? ''
                  : '${skill.sourceLabel}技能 · ${detail.strings('triggers').isEmpty ? '仅手动选择' : '支持自动意图匹配'}',
              showUse: vm.canManage && hasComposer && skill != null,
              onUse:
                  skill != null &&
                      skill.available &&
                      issue.isEmpty &&
                      !vm.busy &&
                      (detail != null || skill['revision'] == null) &&
                      !vm.loadingDetail
                  ? () => Navigator.pop(
                      context,
                      SkillChoice(skill.id, skill.name),
                    )
                  : null,
            );
            if (box.maxHeight < MediaQuery.textScalerOf(context).scale(220)) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [header, body, footer],
                ),
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Flexible(child: SingleChildScrollView(child: body)),
                footer,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.skill,
    required this.inset,
    required this.showToggle,
    required this.onToggle,
  });
  final SkillSummary? skill;
  final double inset;
  final bool showToggle;
  final ValueChanged<bool>? onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final item = skill;
    final compact = inset < 24;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.border.withValues(alpha: .7)),
        ),
      ),
      child: Row(
        children: [
          if (item != null) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.accent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(skillIcon(item.id), size: 20, color: colors.primary),
            ),
            SizedBox(width: compact ? 8 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Tooltip(
                          message: item.name,
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 8),
                        ZoraBadge(item.sourceLabel),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  SelectableText(
                    [
                      if (compact) item.sourceLabel,
                      item.id,
                      if (item.version.isNotEmpty) 'v${item.version}',
                    ].join(' · '),
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontFamilyFallback: const [
                        'SF Mono',
                        'Menlo',
                        'monospace',
                      ],
                      fontSize: 11.5,
                      height: 1.5,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
            if (showToggle) ...[
              SizedBox(width: compact ? 8 : 16),
              ZoraSwitch(
                label: '启用或停用技能',
                value: item.enabled,
                onChanged: onToggle,
              ),
            ],
          ] else
            const Expanded(child: Text('技能详情')),
          SizedBox(width: compact ? 4 : 10),
          ZoraIconButton(
            tooltip: '关闭详情',
            icon: LucideIcons.x,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.inset,
    required this.surface,
    required this.caption,
    required this.showUse,
    required this.onUse,
  });
  final double inset;
  final Color surface;
  final String caption;
  final bool showUse;
  final VoidCallback? onUse;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: 14),
      decoration: BoxDecoration(
        color: surface.withValues(alpha: .8),
        border: Border(
          top: BorderSide(color: colors.border.withValues(alpha: .7)),
        ),
      ),
      child: Row(
        children: [
          if (inset >= 24)
            Expanded(
              child: Text(
                caption,
                style: TextStyle(fontSize: 11, color: colors.mutedForeground),
              ),
            ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  ZoraButton(
                    variant: ZoraButtonVariant.outline,

                    onPressed: () => Navigator.pop(context),
                    child: const Text('关闭'),
                  ),
                  if (showUse)
                    ZoraButton(onPressed: onUse, child: const Text('在对话中使用')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
