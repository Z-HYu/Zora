/// 技能管理页面（View）。
///
/// # 本文件包含
/// - 技能列表 / 详情 UI，状态来自 [SkillsViewModel]
///
/// # 同目录
/// - `skills_view_model.dart`：列表与 toggle
/// - `skills_repository.dart`：skill.list / skill.toggle 命令
///
/// # 未来扩展
/// - 安装 / 卸载 skill 包：Repository 加 API，Page 加入口
/// - 触发词编辑、测试样例：保持 VM 无 Widget
/// - 模板对齐 runs：禁止在 Page 内直接 AgentClient.events.listen
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../ui/shell_layout.dart';
import 'skills_view_model.dart';

class SkillsPage extends StatefulWidget {
  final VoidCallback? onClose;
  final SkillsViewModel? viewModel;

  const SkillsPage({super.key, this.onClose, this.viewModel});

  @override
  State<SkillsPage> createState() => _SkillsPageState();
}

class _SkillsPageState extends State<SkillsPage> {
  late final SkillsViewModel _viewModel;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _viewModel = widget.viewModel ?? SkillsViewModel();
    _viewModel.addListener(_onViewModelChanged);
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onViewModelChanged);
    _scrollController.dispose();
    if (widget.viewModel == null) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  void _onViewModelChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final compact = ShellLayout.isCompact(MediaQuery.sizeOf(context).width);
    if (compact) {
      return _buildCompact(theme);
    }
    return _buildWide(theme);
  }

  Widget _buildCompact(ShadThemeData theme) {
    final mutedTextColor = theme.colorScheme.mutedForeground;
    final selected = _viewModel.selectedSkillId;
    return ColoredBox(
      color: theme.colorScheme.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              '技能',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.foreground,
              ),
            ),
          ),
          SizedBox(height: 48, child: _buildSkillPicker(theme, compact: true)),
          const Divider(height: 1),
          Expanded(
            child: selected == null
                ? Center(
                    child: Text(
                      _viewModel.isLoading ? '正在扫描技能…' : '选择技能查看详细属性',
                      style: TextStyle(fontSize: 13, color: mutedTextColor),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(left: 16, top: 16),
                    child: _buildDetailPane(
                      _viewModel.skills.firstWhere((s) => s['id'] == selected),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildWide(ShadThemeData theme) {
    final sidebarBg = theme.colorScheme.card;
    final contentBg = theme.colorScheme.background;
    final borderColor = theme.colorScheme.border;
    final mutedTextColor = theme.colorScheme.mutedForeground;

    return Row(
      children: [
        Container(
          width: 220,
          decoration: BoxDecoration(
            color: sidebarBg,
            border: Border(right: BorderSide(color: borderColor)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '本地智能体技能',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: mutedTextColor,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(child: _buildSkillPicker(theme, compact: false)),
              if (widget.onClose != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ShadButton(
                      size: ShadButtonSize.sm,
                      onPressed: widget.onClose,
                      child: const Text('返回主页'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: contentBg,
            padding: const EdgeInsets.only(
              left: 32,
              top: 32,
              bottom: 32,
              right: 0,
            ),
            child: _viewModel.selectedSkillId == null
                ? Center(
                    child: Text(
                      '选择技能查看详细属性',
                      style: TextStyle(fontSize: 13, color: mutedTextColor),
                    ),
                  )
                : _buildDetailPane(
                    _viewModel.skills.firstWhere(
                      (s) => s['id'] == _viewModel.selectedSkillId,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildSkillPicker(ShadThemeData theme, {required bool compact}) {
    final headerTextColor = theme.colorScheme.foreground;
    final mutedTextColor = theme.colorScheme.mutedForeground;
    final borderColor = theme.colorScheme.border;

    if (_viewModel.isLoading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_viewModel.skills.isEmpty) {
      return Center(
        child: Text(
          '暂未扫描到本地技能',
          style: TextStyle(fontSize: 11, color: mutedTextColor),
        ),
      );
    }

    if (compact) {
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: _viewModel.skills.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final skill = _viewModel.skills[index];
          final skillId = skill['id'] as String;
          final isSelected = _viewModel.selectedSkillId == skillId;
          return GestureDetector(
            onTap: () => _viewModel.selectSkill(skillId),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? theme.colorScheme.accent
                    : theme.colorScheme.muted,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? borderColor : Colors.transparent,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                skill['name'] as String,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? headerTextColor : mutedTextColor,
                ),
              ),
            ),
          );
        },
      );
    }

    return ListView.builder(
      itemCount: _viewModel.skills.length,
      itemBuilder: (context, index) {
        final skill = _viewModel.skills[index];
        final skillId = skill['id'] as String;
        final isSelected = _viewModel.selectedSkillId == skillId;
        final isEnabled = skill['enabled'] == true;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () {
              _viewModel.selectSkill(skillId);
            },
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isSelected
                    ? theme.colorScheme.accent
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: isSelected ? Border.all(color: borderColor) : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          skill['name'] as String,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? headerTextColor
                                : mutedTextColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'v${skill['version']}',
                          style: TextStyle(fontSize: 9, color: mutedTextColor),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: isEnabled ? Colors.green : Colors.grey,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailPane(dynamic skill) {
    final theme = ShadTheme.of(context);
    final headerTextColor = theme.colorScheme.foreground;
    final mutedTextColor = theme.colorScheme.mutedForeground;
    final borderColor = theme.colorScheme.border;

    final isEnabled = skill['enabled'] == true;
    final triggers =
        (skill['triggers'] as List<dynamic>?)
            ?.map((t) => t.toString())
            .toList() ??
        [];
    final tools =
        (skill['tools'] as List<dynamic>?)?.map((t) => t.toString()).toList() ??
        [];
    final permissions = skill['permissions'] as List<dynamic>? ?? [];
    final instructions = skill['instructions'] as String? ?? '';

    return RawScrollbar(
      controller: _scrollController,
      thumbColor: theme.colorScheme.mutedForeground.withOpacity(
        Theme.of(context).brightness == Brightness.dark ? 0.45 : 0.65,
      ),
      thickness: 6.0,
      radius: const Radius.circular(3.0),
      padding: const EdgeInsets.only(right: 2.0),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          controller: _scrollController,
          child: Padding(
            padding: const EdgeInsets.only(right: 32.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row with Name and Switch
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            skill['name'] as String,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: headerTextColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ID: ${skill['id']} | 版本: v${skill['version']}',
                            style: TextStyle(
                              fontSize: 11,
                              color: mutedTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Enabled toggle switch
                    Row(
                      children: [
                        Text(
                          isEnabled ? '已启用' : '已禁用',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isEnabled ? Colors.green : mutedTextColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Switch(
                            value: isEnabled,
                            activeColor: Colors.green,
                            onChanged: (value) {
                              _viewModel.toggleSkill(
                                skill['id'] as String,
                                value,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 16),
                Text(
                  skill['description'] as String,
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.foreground,
                    height: 1.5,
                  ),
                ),

                const Divider(height: 32),

                // Triggers section
                _buildSectionHeader('意图触发词 (Triggers)'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: triggers
                      .map((t) => _buildChip(t, Colors.blue))
                      .toList(),
                ),

                const SizedBox(height: 24),

                // Tools section
                _buildSectionHeader('声明调用工具 (Tools)'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: tools.isEmpty
                      ? [
                          Text(
                            '无工具声明',
                            style: TextStyle(
                              fontSize: 11,
                              color: mutedTextColor,
                            ),
                          ),
                        ]
                      : tools.map((t) => _buildChip(t, Colors.indigo)).toList(),
                ),

                const SizedBox(height: 24),

                // Permissions section
                _buildSectionHeader('权限声明 (Permissions)'),
                const SizedBox(height: 8),
                if (permissions.isEmpty)
                  Text(
                    '无需特殊敏感权限',
                    style: TextStyle(fontSize: 11, color: mutedTextColor),
                  )
                else
                  Column(
                    children: permissions.map((p) {
                      final risk = p['risk']?.toString().toLowerCase() ?? 'low';
                      Color riskColor;
                      if (risk == 'high' || risk == 'critical') {
                        riskColor = theme.colorScheme.destructive;
                      } else if (risk == 'medium') {
                        riskColor = theme.colorScheme.ring;
                      } else {
                        riskColor = theme.colorScheme.primary;
                      }

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.muted,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: riskColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: riskColor.withOpacity(0.2),
                                ),
                              ),
                              child: Text(
                                risk.toUpperCase(),
                                style: TextStyle(
                                  color: riskColor,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p['id'] as String,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: headerTextColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    p['reason'] as String,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: mutedTextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),

                const SizedBox(height: 24),

                // SOP markdown instructions
                _buildSectionHeader('智能体执行标准 (SOP Instructions)'),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    instructions,
                    style: TextStyle(
                      fontFamily: 'SF Mono',
                      fontFamilyFallback: const [
                        'SF Pro Text',
                        'PingFang SC',
                        'Microsoft YaHei',
                      ],
                      fontSize: 11,
                      color: theme.colorScheme.foreground,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    final theme = ShadTheme.of(context);
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.foreground,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildChip(String label, Color baseColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: baseColor.withOpacity(isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: baseColor.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isDark ? baseColor.withOpacity(0.85) : baseColor,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}
