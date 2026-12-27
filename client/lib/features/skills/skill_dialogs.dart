import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:zora_flutter/ui/components/components.dart';

import 'skill_catalog.dart';
import 'skill_models.dart';

Future<void> importSkill(
  BuildContext context,
  SkillCatalog vm,
  Object scope,
) async {
  if (!vm.owns(scope)) return;
  String? folder;
  try {
    folder = await FilePicker.getDirectoryPath(
      dialogTitle: context.l10n.skillChooseFolder,
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.l10n.skillPickerUnavailable)),
      );
    }
    return;
  }
  if (folder == null || !context.mounted || !vm.owns(scope)) return;
  final result = await vm.command('skill.import.preview', {'path': folder});
  if (result == null || !context.mounted || !vm.owns(scope)) return;
  final pack = SkillDetail(result);
  final old = result['previous'] is Map
      ? SkillDetail(SkillData.from(result['previous'] as Map))
      : null;
  final blocked = pack.strings('blockers');
  final same = result['unchanged'] == true;
  final enabled = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        same
            ? context.l10n.skillAlreadyInstalled
            : old == null
            ? context.l10n.skillConfirmImport
            : context.l10n.skillConfirmUpdate,
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "${result['name']} · ${result['version']}",
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text("${result['description']}"),
              const SizedBox(height: 10),
              SelectableText(context.l10n.skillSourcePath(folder!)),
              Text(
                context.l10n.skillIncludedFiles(
                  pack.strings('files').join(_separator(context)),
                ),
              ),
              if (blocked.isNotEmpty)
                Text(
                  context.l10n.skillBlockers(blocked.join(_separator(context))),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (old != null && !same) ...[
                const Divider(height: 28),
                Text(
                  context.l10n.skillPreviousVersion(
                    old.data['version'].toString(),
                  ),
                ),
                _declarations(context, old),
                ExpansionTile(
                  title: Text(context.l10n.skillShowPrevious),
                  children: [SelectableText(old.instructions)],
                ),
              ],
              const Divider(height: 28),
              _declarations(context, pack),
              for (final tool in pack.records('tools_available'))
                Text(
                  '${tool["name"]} · ${skillRiskLabel(context.l10n, tool["risk"])}',
                ),
              const SizedBox(height: 8),
              SelectableText(pack.instructions),
              const SizedBox(height: 12),
              Text(context.l10n.skillReviewNotice),
            ],
          ),
        ),
      ),
      actions: [
        ZoraButton(
          variant: ZoraButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
          child: Text(
            same ? context.l10n.skillClose : context.l10n.skillCancel,
          ),
        ),
        if (!same)
          ZoraButton(
            variant: ZoraButtonVariant.secondary,
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              old == null
                  ? context.l10n.skillInstallOnly
                  : context.l10n.skillUpdateDisable,
            ),
          ),
        if (!same && blocked.isEmpty)
          ZoraButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              old == null
                  ? context.l10n.skillInstallEnable
                  : context.l10n.skillUpdateEnable,
            ),
          ),
      ],
    ),
  );
  if (!context.mounted || !vm.owns(scope)) return;
  if (enabled == null) {
    await vm.command('skill.import.cancel');
  } else {
    await vm.command('skill.import.commit', {
      'token': result['token'],
      'enabled': enabled,
    });
  }
}

String _separator(BuildContext context) =>
    context.l10n.localeName == 'zh' ? '、' : ', ';

Widget _declarations(BuildContext context, SkillDetail detail) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      detail.strings('triggers').isEmpty
          ? context.l10n.skillNoDeclaredTriggers
          : context.l10n.skillTriggers(
              detail.strings('triggers').join(_separator(context)),
            ),
    ),
    Text(
      context.l10n.skillTools(
        detail.strings('tools').isEmpty
            ? context.l10n.skillNoTools
            : detail.strings('tools').join(_separator(context)),
      ),
    ),
    for (final p in detail.records('permissions'))
      Text(skillPermissionSummary(context.l10n, p)),
  ],
);

Future<void> confirmSkillChange(
  BuildContext context,
  SkillCatalog vm,
  SkillSummary skill, {
  required Object scope,
  SkillData? version,
}) async {
  if (!vm.owns(scope)) return;
  final remove = version == null;
  final label = remove
      ? context.l10n.skillUninstall
      : context.l10n.skillRollback;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        context.l10n.skillChangeQuestion(
          label,
          skill.displayName(context.l10n),
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              remove
                  ? context.l10n.skillUninstallWarning
                  : context.l10n.skillRollbackWarning(
                      version['version'].toString(),
                    ),
            ),
            if (!remove) _declarations(context, SkillDetail(version)),
          ],
        ),
      ),
      actions: [
        ZoraButton(
          variant: ZoraButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.skillCancel),
        ),
        ZoraButton(
          variant: remove
              ? ZoraButtonVariant.danger
              : ZoraButtonVariant.primary,
          onPressed: () => Navigator.pop(context, true),
          child: Text(label),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted && vm.owns(scope)) {
    await vm.command(remove ? 'skill.uninstall' : 'skill.rollback', {
      ...skill.target,
      if (!remove) 'digest': version['digest'],
    });
  }
}

class MatchPreview extends ConsumerStatefulWidget {
  const MatchPreview(this.vm, this.scope, {super.key});
  final Object scope;
  final SkillCatalog vm;
  @override
  ConsumerState<MatchPreview> createState() => _MatchPreviewState();
}

class _MatchPreviewState extends ConsumerState<MatchPreview> {
  String text = '';
  String? result;
  @override
  Widget build(BuildContext context) {
    final scope = ref.watch(
      skillCatalogProvider.select((state) => state.scope),
    );
    if (scope != widget.scope) {
      return AlertDialog(content: Text(context.l10n.skillConnectionChanged));
    }
    return AlertDialog(
      title: Text(context.l10n.skillPreviewTriggers),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.skillPreviewIntro),
            const SizedBox(height: 12),
            ZoraField(
              autofocus: true,
              hint: context.l10n.skillPreviewHint,
              onChanged: (v) => text = v,
            ),
            if (result != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(result!),
              ),
          ],
        ),
      ),
      actions: [
        ZoraButton(
          variant: ZoraButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.skillClose),
        ),
        ZoraButton(
          onPressed: () async {
            if (text.trim().isEmpty || !widget.vm.owns(widget.scope)) return;
            final reply = await widget.vm.command('skill.match.preview', {
              'input': text,
            });
            if (!mounted || !widget.vm.owns(widget.scope)) return;
            final data = SkillDetail(reply ?? {});
            final hits = data.records('candidates');
            setState(
              () => result = [
                if (reply == null)
                  ref.read(skillCatalogProvider).error ??
                      context.l10n.skillTryAgain
                else if (hits.isEmpty)
                  context.l10n.skillNoTriggers,
                for (final hit in hits) '${hit["skillId"]} · ${hit["reason"]}',
                ...data.strings('blocked'),
              ].join('\n'),
            );
          },
          child: Text(context.l10n.skillTest),
        ),
      ],
    );
  }
}
