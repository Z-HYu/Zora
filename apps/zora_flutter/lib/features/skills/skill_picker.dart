import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:zora_flutter/ui/components/components.dart';

import 'skill_catalog.dart';
import 'skill_models.dart';

class SkillPicker extends StatefulWidget {
  const SkillPicker({super.key});
  @override
  State<SkillPicker> createState() => _SkillPickerState();
}

class _SkillPickerState extends State<SkillPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l10n.skillPickerTitle),
    content: SizedBox(
      width: 420,
      height: 360,
      child: Column(
        children: [
          ZoraField(
            kind: ZoraFieldKind.search,
            autofocus: true,
            hint: context.l10n.skillSearchHint,
            onChanged: (value) =>
                setState(() => query = value.trim().toLowerCase()),
          ),
          Expanded(
            child: Consumer(
              builder: (context, ref, _) => ListView(
                children: [
                  if (query.isEmpty) ...[
                    ListTile(
                      title: Text(context.l10n.skillAutoMatch),
                      leading: const Icon(Icons.auto_awesome_outlined),
                      onTap: () => Navigator.pop(
                        context,
                        SkillChoice('', context.l10n.skillAutoMatch),
                      ),
                    ),
                    ListTile(
                      title: Text(context.l10n.skillNoneForMessage),
                      leading: const Icon(Icons.block),
                      onTap: () => Navigator.pop(
                        context,
                        SkillChoice(null, context.l10n.skillNoneForMessage),
                      ),
                    ),
                    const Divider(),
                  ],
                  for (final skill in ref.watch(
                    skillCatalogProvider.select((s) => s.skills),
                  ))
                    if ('${skill.displayName(context.l10n)} ${skill.displayDescription(context.l10n)}'
                        .toLowerCase()
                        .contains(query))
                      ListTile(
                        title: Text(skill.displayName(context.l10n)),
                        enabled: skill.available,
                        subtitle: Text(
                          skill.available
                              ? skill.displayDescription(context.l10n)
                              : skill.issue.isEmpty
                              ? context.l10n.skillDisabled
                              : skill.issue,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.pop(
                          context,
                          SkillChoice(
                            skill.id,
                            skill.displayName(context.l10n),
                          ),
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
