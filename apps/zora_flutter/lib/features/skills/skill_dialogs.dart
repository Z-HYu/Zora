import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'skill_models.dart';
import 'skills_view_model.dart';

Future<void> importSkill(BuildContext context, SkillsViewModel vm) async {
  String? folder;
  try {
    folder = await FilePicker.getDirectoryPath(
      dialogTitle: '选择包含 SKILL.md 的文件夹',
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('无法打开文件选择器')));
    }
    return;
  }
  if (folder == null || !context.mounted) return;
  final result = await vm.command('skill.import.preview', {'path': folder});
  if (result == null || !context.mounted) return;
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
            ? '当前版本已安装'
            : old == null
            ? '确认导入'
            : '确认更新',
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
              SelectableText('来源  $folder'),
              Text('包含文件  ${pack.strings("files").join("、")}'),
              if (blocked.isNotEmpty)
                Text(
                  '需要适配  ${blocked.join("，")}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (old != null && !same) ...[
                const Divider(height: 28),
                Text('原版本  ${old.data["version"]}'),
                _declarations(old),
                ExpansionTile(
                  title: const Text('查看旧版指令'),
                  children: [SelectableText(old.instructions)],
                ),
              ],
              const Divider(height: 28),
              _declarations(pack),
              for (final tool in pack.records('tools_available'))
                Text('${tool["name"]} · ${tool["risk"]}'),
              const SizedBox(height: 8),
              SelectableText(pack.instructions),
              const SizedBox(height: 12),
              const Text('请核对指令和权限。安装不会运行脚本，启用也不会跳过工具审批。'),
            ],
          ),
        ),
      ),
      actions: [
        ZoraButton(
          variant: ZoraButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
          child: Text(same ? '关闭' : '取消'),
        ),
        if (!same)
          ZoraButton(
            variant: ZoraButtonVariant.secondary,
            onPressed: () => Navigator.pop(context, false),
            child: Text(old == null ? '仅安装' : '更新并停用'),
          ),
        if (!same && blocked.isEmpty)
          ZoraButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(old == null ? '安装并启用' : '更新并启用'),
          ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (enabled == null) {
    await vm.command('skill.import.cancel');
  } else {
    await vm.command('skill.import.commit', {
      'token': result['token'],
      'enabled': enabled,
    });
  }
}

Widget _declarations(SkillDetail detail) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text('触发词  ${detail.strings("triggers").join("、")}'),
    Text(
      '工具  ${detail.strings("tools").isEmpty ? "无" : detail.strings("tools").join("、")}',
    ),
    for (final p in detail.records('permissions'))
      Text('${p["risk"]} · ${p["id"]} · ${p["reason"]}'),
  ],
);

Future<void> confirmSkillChange(
  BuildContext context,
  SkillsViewModel vm,
  SkillSummary skill, {
  SkillData? version,
}) async {
  final remove = version == null;
  final label = remove ? '卸载' : '回滚';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('$label「${skill.name}」？'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              remove
                  ? '将停止使用该技能的任务并撤销待审批操作。原始文件、历史记录及用户产物会保留。'
                  : '恢复到 ${version["version"]}，新任务将使用以下工具和权限。',
            ),
            if (!remove) _declarations(SkillDetail(version)),
          ],
        ),
      ),
      actions: [
        ZoraButton(
          variant: ZoraButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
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
  if (ok == true && context.mounted) {
    await vm.command(remove ? 'skill.uninstall' : 'skill.rollback', {
      ...skill.target,
      if (!remove) 'digest': version['digest'],
    });
  }
}

class MatchPreview extends StatefulWidget {
  const MatchPreview(this.vm, {super.key});
  final SkillsViewModel vm;
  @override
  State<MatchPreview> createState() => _MatchPreviewState();
}

class _MatchPreviewState extends State<MatchPreview> {
  String text = '';
  String? result;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('测试自动匹配'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ZoraField(
            autofocus: true,
            hint: '输入示例消息，不会执行任务',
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
        child: const Text('关闭'),
      ),
      ZoraButton(
        onPressed: () async {
          if (text.trim().isEmpty) return;
          final reply = await widget.vm.command('skill.match.preview', {
            'input': text,
          });
          if (!mounted) return;
          final data = SkillDetail(reply ?? {});
          final hits = data.records('candidates');
          setState(
            () => result = [
              if (reply == null)
                widget.vm.error ?? '请重试'
              else if (hits.isEmpty)
                '没有匹配的技能'
              else if (hits.length > 1)
                '匹配到多个技能，请手动选择',
              for (final hit in hits) '${hit["skillId"]} · ${hit["reason"]}',
              ...data.strings('blocked'),
            ].join('\n'),
          );
        },
        child: const Text('测试'),
      ),
    ],
  );
}
