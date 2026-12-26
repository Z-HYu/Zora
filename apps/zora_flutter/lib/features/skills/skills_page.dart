import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'skill_card.dart';
import 'skill_details.dart';
import 'skill_dialogs.dart';
import 'skill_models.dart';
import 'skill_catalog.dart';

class SkillsPage extends ConsumerStatefulWidget {
  const SkillsPage({super.key, this.onClose, this.onUseSkill});
  final ValueChanged<SkillChoice>? onUseSkill;
  final VoidCallback? onClose;
  @override
  ConsumerState<SkillsPage> createState() => _SkillsPageState();
}

class _SkillsPageState extends ConsumerState<SkillsPage> {
  String _filter = '全部';

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(skillCatalogProvider);
    final vm = ref.read(skillCatalogProvider.notifier);
    final colors = ShadTheme.of(context).colorScheme;
    return Material(
      color: colors.card,
      child: LayoutBuilder(
        builder: (context, box) {
          final items = catalog.visible(_filter);
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns = box.maxWidth >= 600 * scale.clamp(1, 1.5) ? 2 : 1;
          final inset = box.maxWidth < 480 ? 16.0 : 24.0;
          final header = _Header(
            vm: vm,
            catalog: catalog,
            filter: _filter,
            onFilter: (filter) => setState(() => _filter = filter),
            onClose: widget.onClose,
            inset: inset,
          );
          return CustomScrollView(
            key: PageStorageKey('skills-$_filter'),
            slivers: [
              if (box.maxHeight >= 360 * scale)
                PinnedHeaderSliver(child: header)
              else
                SliverToBoxAdapter(child: header),
              if (catalog.busy)
                const SliverToBoxAdapter(child: ZoraProgress(minHeight: 2)),
              if (catalog.error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: inset,
                      vertical: 8,
                    ),
                    child: ZoraAlert(
                      catalog.error!,
                      tone: ZoraTone.danger,
                      trailing: ZoraIconButton(
                        tooltip: '关闭提示',
                        onPressed: vm.clearError,
                        icon: Icons.close,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              if (items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      catalog.isLoading
                          ? '正在加载技能…'
                          : catalog.skills.isEmpty
                          ? '暂无已安装技能'
                          : '没有符合条件的技能',
                      style: TextStyle(
                        color: colors.mutedForeground,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              if (items.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.all(inset),
                  sliver: SliverList.separated(
                    itemCount: (items.length / columns).ceil(),
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (context, row) {
                      Widget card(int index) {
                        if (index >= items.length) {
                          return const SizedBox.shrink();
                        }
                        final item = items[index];
                        return SkillCard(
                          key: ValueKey(item.id),
                          skill: item,
                          canManage: catalog.canManage,
                          busy: catalog.busy,
                          onToggle: (value) {
                            if (vm.owns(catalog.scope)) {
                              vm.toggleSkill(item.id, value);
                            }
                          },
                          onDetails: () => showSkillDetails(
                            this.context,
                            vm,
                            item,
                            scope: catalog.scope,
                            onUseSkill: widget.onUseSkill,
                          ),
                        );
                      }

                      if (columns == 1) return card(row);
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: card(row * 2)),
                            const SizedBox(width: 16),
                            Expanded(child: card(row * 2 + 1)),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.vm,
    required this.catalog,
    required this.onClose,
    required this.inset,
    required this.filter,
    required this.onFilter,
  });
  final String filter;
  final ValueChanged<String> onFilter;
  final SkillCatalog vm;
  final SkillCatalogState catalog;
  final VoidCallback? onClose;
  final double inset;
  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '本地智能体技能',
          style: TextStyle(
            fontSize: 16,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          catalog.canManage
              ? '开启或停用已安装技能，控制对话中的自动调用能力'
              : '请在运行 Agent 的桌面端管理技能。',
          style: TextStyle(
            fontSize: 11.5,
            height: 1.5,
            color: colors.mutedForeground,
          ),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _SkillMenu(vm, catalog, filter, onFilter),
        if (catalog.canManage)
          ZoraButton(
            variant: ZoraButtonVariant.outline,

            onPressed: catalog.busy
                ? null
                : () => importSkill(context, vm, catalog.scope),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 14, color: colors.primary),
                const SizedBox(width: 6),
                const Text('导入技能'),
              ],
            ),
          ),
        if (onClose != null)
          ZoraButton(onPressed: onClose, child: const Text('返回主页')),
      ],
    );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: 16),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(
          bottom: BorderSide(color: colors.border.withValues(alpha: .6)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final stacked =
              box.maxWidth <
              520 *
                  (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1, 2);
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 12), actions],
            );
          }
          return Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: 12),
              Flexible(
                fit: FlexFit.loose,
                child: Align(alignment: Alignment.centerRight, child: actions),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SkillMenu extends StatelessWidget {
  const _SkillMenu(this.vm, this.catalog, this.filter, this.onFilter);
  final String filter;
  final ValueChanged<String> onFilter;
  final SkillCatalog vm;
  final SkillCatalogState catalog;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return ZoraPopover<String>(
      tooltip: '筛选与更多操作',
      onSelected: (value) {
        if (!vm.owns(catalog.scope)) return;
        if (value == '刷新技能') {
          if (catalog.canManage) {
            vm.command('skill.rescan');
          } else {
            vm.refresh();
          }
        } else if (value == '测试匹配') {
          showDialog<void>(
            context: context,
            builder: (_) => MatchPreview(vm, catalog.scope),
          );
        } else {
          onFilter(value);
        }
      },
      itemBuilder: (_) => [
        for (final f in ['全部', '启用', '停用', '异常', '内置', '导入'])
          CheckedPopupMenuItem(
            value: f,
            height: 36,
            checked: filter == f,
            child: Text(f),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: '刷新技能',
          height: 36,
          enabled: !catalog.busy,
          child: const Text('刷新技能'),
        ),
        if (catalog.canManage)
          PopupMenuItem(
            value: '测试匹配',
            height: 36,
            enabled: !catalog.busy,
            child: const Text('测试匹配'),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32, minWidth: 32),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (filter != '全部')
              Text(
                filter,
                style: TextStyle(color: colors.primary, fontSize: 12),
              ),
            Icon(
              filter == '全部' ? Icons.more_horiz : Icons.filter_list,
              size: 18,
              color: colors.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }
}
