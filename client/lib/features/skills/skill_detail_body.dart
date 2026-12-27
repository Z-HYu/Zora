import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/ui/components/components.dart';

import 'skill_catalog.dart';
import 'skill_dialogs.dart';
import 'skill_instructions.dart';
import 'skill_models.dart';

class SkillDetailBody extends StatelessWidget {
  const SkillDetailBody({
    super.key,
    required this.vm,
    required this.catalog,
    required this.details,
    required this.retry,
    required this.skill,
    required this.issue,
    required this.inset,
    required this.surface,
  });

  final SkillCatalog vm;
  final SkillCatalogState catalog;
  final AsyncValue<SkillDetail>? details;
  final VoidCallback retry;
  final SkillSummary skill;
  final String issue;
  final double inset;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final detail = details?.value;
    final panel = BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: colors.border),
    );
    return Padding(
      padding: EdgeInsets.all(inset),
      child: Column(
        spacing: 16,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (catalog.error != null)
            ZoraAlert(
              catalog.error!,
              tone: ZoraTone.danger,
              trailing: ZoraIconButton(
                tooltip: context.l10n.skillDismiss,
                onPressed: vm.clearError,
                icon: Icons.close,
                size: 24,
              ),
            ),
          if (details?.error case final error?)
            ZoraAlert(skillError(error, context.l10n), tone: ZoraTone.danger),
          if (skill.displayDescription(context.l10n).isNotEmpty)
            Text(
              skill.displayDescription(context.l10n),
              style: const TextStyle(fontSize: 13, height: 1.625),
            ),
          if (issue.isNotEmpty) ZoraAlert(issue, tone: ZoraTone.danger),
          if (!catalog.canManage)
            Text(context.l10n.skillDesktopOnly)
          else if (details?.isLoading == true)
            const ZoraProgress(minHeight: 2)
          else if (detail == null && skill['revision'] != null)
            ZoraButton(
              variant: ZoraButtonVariant.ghost,
              onPressed: retry,
              child: Text(context.l10n.skillRetryDetail),
            )
          else if (detail != null) ...[
            _AutoMatch(
              panel: panel,
              triggers: detail.strings('triggers'),
              value: skill.automatic,
              onChanged: !catalog.busy && issue.isEmpty
                  ? (value) {
                      if (vm.owns(catalog.scope)) {
                        vm.command('skill.configure', {
                          ...skill.target,
                          'auto': value,
                        });
                      }
                    }
                  : null,
            ),
            ..._records(context, detail, panel),
            SkillInstructions(instructions: detail.instructions, panel: panel),
            if (skill.source == 'managed') ...[
              _Disclosure(
                title: context.l10n.skillVersions,
                summary: 'v${skill.version}',
                panel: panel,
                children: [
                  for (final version in detail.records('versions'))
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${version["version"]} · ${version["digest"].toString().characters.take(10)}',
                          ),
                        ),
                        if (version['digest'] == skill['digest'])
                          Text(context.l10n.skillVersionCurrent)
                        else
                          ZoraButton(
                            variant: ZoraButtonVariant.ghost,
                            onPressed: catalog.busy
                                ? null
                                : () => confirmSkillChange(
                                    context,
                                    vm,
                                    skill,
                                    scope: catalog.scope,
                                    version: version,
                                  ),
                            child: Text(context.l10n.skillRollback),
                          ),
                      ],
                    ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: ZoraButton(
                  variant: ZoraButtonVariant.danger,
                  small: true,
                  onPressed: catalog.busy
                      ? null
                      : () => confirmSkillChange(
                          context,
                          vm,
                          skill,
                          scope: catalog.scope,
                        ),
                  icon: const Icon(LucideIcons.trash2, size: 16),
                  child: Text(context.l10n.skillUninstallAction),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  List<Widget> _records(
    BuildContext context,
    SkillDetail detail,
    BoxDecoration panel,
  ) {
    final tools = detail.strings('tools');
    final permissions = detail.records('permissions');
    final history = detail.records('history');
    final strings = context.l10n;
    final material = MaterialLocalizations.of(context);
    String time(SkillData entry) {
      final ms = entry['created_at'];
      if (ms is! int) return '—';
      final date = DateTime.fromMillisecondsSinceEpoch(ms);
      final clock = material.formatTimeOfDay(
        TimeOfDay.fromDateTime(date),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      return '${material.formatCompactDate(date)} $clock';
    }

    final cards = [
      if (tools.isNotEmpty || permissions.isNotEmpty)
        _Disclosure(
          title: context.l10n.skillToolsPermissions,
          summary: skill.permissionLabel(context.l10n),
          panel: panel,
          children: [
            if (tools.isNotEmpty) SelectableText(tools.join(' · ')),
            for (final p in permissions)
              Text(skillPermissionSummary(strings, p)),
          ],
        ),
      if (history.isNotEmpty)
        _Disclosure(
          title: context.l10n.skillRecent,
          summary: time(history.first),
          panel: panel,
          children: [
            for (final h in history)
              Text(
                strings.skillHistoryEntry(
                  time(h),
                  h['version']?.toString() ?? '—',
                  h['selection'] == 'explicit'
                      ? strings.skillManual
                      : strings.skillAutomatic,
                  skillStatusLabel(strings, h['status']),
                ),
              ),
          ],
        ),
    ];
    if (cards.length < 2 ||
        inset < 24 ||
        MediaQuery.textScalerOf(context).scale(12) > 15) {
      return cards;
    }
    return [
      Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final card in cards) Expanded(child: card)],
      ),
    ];
  }
}

class _AutoMatch extends StatelessWidget {
  const _AutoMatch({
    required this.panel,
    required this.triggers,
    required this.value,
    required this.onChanged,
  });
  final BoxDecoration panel;
  final List<String> triggers;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Container(
      decoration: panel,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.skillAutoMatch,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      context.l10n.skillAutoHint,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              ZoraSwitch(
                label: context.l10n.skillAutoMatch,
                value: value,
                onChanged: onChanged,
              ),
            ],
          ),
          if (triggers.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final trigger in triggers) ZoraBadge(trigger)],
            ),
        ],
      ),
    );
  }
}

class _Disclosure extends StatelessWidget {
  const _Disclosure({
    required this.title,
    required this.summary,
    required this.panel,
    required this.children,
  });
  final String title;
  final String summary;
  final BoxDecoration panel;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return DecoratedBox(
      decoration: panel,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        dense: true,
        iconColor: colors.primary,
        collapsedIconColor: colors.mutedForeground,
        title: Text(
          title,
          style: TextStyle(
            color: colors.foreground,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          summary,
          style: TextStyle(fontSize: 11, color: colors.mutedForeground),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: children,
          ),
        ],
      ),
    );
  }
}
