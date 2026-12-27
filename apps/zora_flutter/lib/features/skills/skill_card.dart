import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:zora_flutter/ui/components/components.dart';

import 'skill_controls.dart';
import 'skill_models.dart';

class SkillCard extends StatefulWidget {
  const SkillCard({
    super.key,
    required this.skill,
    required this.canManage,
    required this.busy,
    required this.onToggle,
    required this.onDetails,
  });
  final SkillSummary skill;
  final bool canManage;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDetails;

  @override
  State<SkillCard> createState() => _SkillCardState();
}

class _SkillCardState extends State<SkillCard> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final skill = widget.skill;
    final canToggle = !widget.busy && (skill.issue.isEmpty || skill.enabled);
    final muted = colors.mutedForeground;
    final fill = theme.brightness == Brightness.dark
        ? colors.muted
        : colors.secondary;
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: skill.available ? fill : Color.lerp(colors.card, fill, .65),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hovered
                ? colors.primary.withValues(alpha: .4)
                : colors.border,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: skill.available ? colors.accent : colors.muted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        skillIcon(skill.id),
                        size: 16,
                        color: skill.available ? colors.primary : muted,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            skill.displayName(context.l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.foreground,
                              fontSize: 14,
                              height: 1.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            skill.version.isEmpty ? '—' : 'v${skill.version}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'JetBrains Mono',
                              fontFamilyFallback: const [
                                'SF Mono',
                                'Menlo',
                                'monospace',
                              ],
                              color: muted,
                              fontSize: 11,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (widget.canManage)
                      ZoraSwitch(
                        key: ValueKey('toggle-${skill.id}'),
                        label: context.l10n.skillEnableName(
                          skill.displayName(context.l10n),
                        ),
                        value: skill.enabled,
                        onChanged: canToggle ? widget.onToggle : null,
                      )
                    else
                      Text(
                        skill.enabled
                            ? context.l10n.skillEnabled
                            : context.l10n.skillDisabled,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  skill.displayDescription(context.l10n),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, height: 1.625, color: muted),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                children: [
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: colors.border.withValues(alpha: .6),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: _PermissionLabel(skill)),
                      const SizedBox(width: 6),
                      ZoraButton(
                        variant: ZoraButtonVariant.ghost,
                        key: ValueKey('details-${skill.id}'),

                        small: true,
                        onPressed: widget.onDetails,
                        child: Text(context.l10n.skillDetailsButton),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionLabel extends StatelessWidget {
  const _PermissionLabel(this.skill);
  final SkillSummary skill;

  @override
  Widget build(BuildContext context) {
    final issue = skill.issue.isNotEmpty;
    final label = issue
        ? (skill.source == 'legacy'
              ? context.l10n.skillMigrate
              : context.l10n.skillIssue)
        : skill.permissionLabel(context.l10n);
    final tone = issue || skill['permission_profile'] == 'high'
        ? ZoraTone.danger
        : skill['permission_profile'] == 'delete_approval'
        ? ZoraTone.warning
        : ZoraTone.neutral;
    return ZoraBadge(label, tone: tone);
  }
}
