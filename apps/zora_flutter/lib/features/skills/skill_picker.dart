import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';

import 'skill_models.dart';
import 'skill_catalog.dart';

class SkillPicker extends StatefulWidget {
  const SkillPicker({super.key});
  @override
  State<SkillPicker> createState() => _SkillPickerState();
}

class _SkillPickerState extends State<SkillPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('本条消息使用的技能'),
    content: SizedBox(
      width: 420,
      height: 360,
      child: Column(
        children: [
          ZoraField(
            kind: ZoraFieldKind.search,
            autofocus: true,
            hint: '搜索名称或描述',
            onChanged: (value) =>
                setState(() => query = value.trim().toLowerCase()),
          ),
          Expanded(
            child: Consumer(
              builder: (context, ref, _) => ListView(
                children: [
                  if (query.isEmpty) ...[
                    ListTile(
                      title: const Text('自动匹配'),
                      leading: const Icon(Icons.auto_awesome_outlined),
                      onTap: () =>
                          Navigator.pop(context, const SkillChoice('', '自动匹配')),
                    ),
                    ListTile(
                      title: const Text('本次不用技能'),
                      leading: const Icon(Icons.block),
                      onTap: () => Navigator.pop(
                        context,
                        const SkillChoice(null, '本次不用技能'),
                      ),
                    ),
                    const Divider(),
                  ],
                  for (final skill in ref.watch(
                    skillCatalogProvider.select((s) => s.skills),
                  ))
                    if ('${skill.name} ${skill.description}'
                        .toLowerCase()
                        .contains(query))
                      ListTile(
                        title: Text(skill.name),
                        enabled: skill.available,
                        subtitle: Text(
                          skill.available
                              ? skill.description
                              : skill.issue.isEmpty
                              ? '已停用'
                              : skill.issue,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.pop(
                          context,
                          SkillChoice(skill.id, skill.name),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
