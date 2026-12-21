import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme.dart';
import 'components.dart';

@Preview(name: 'Zora Sage · 桌面', group: '基础组件', size: Size(1024, 1435))
Widget desktopComponents() => _preview(ThemeMode.light);

@Preview(name: 'Zora Sage · 紧凑深色', group: '基础组件', size: Size(390, 844))
Widget compactComponents() => _preview(ThemeMode.dark);

Widget _preview(ThemeMode mode) => ShadApp(
  debugShowCheckedModeBanner: false,
  theme: ZoraTheme.lightTheme,
  darkTheme: ZoraTheme.darkTheme,
  themeMode: mode,
  materialThemeBuilder: ZoraTheme.buildMaterialTheme,
  home: const ZoraComponentGallery(),
);

/// Interactive samples shared by Widgetbook and Flutter Widget Preview.
class ZoraComponentGallery extends StatefulWidget {
  const ZoraComponentGallery({super.key});
  @override
  State<ZoraComponentGallery> createState() => _ZoraComponentGalleryState();
}

class _ZoraComponentGalleryState extends State<ZoraComponentGallery> {
  int generation = 0;
  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    return Scaffold(
      backgroundColor: p.colors.card,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 20,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  '常用基础组件样式  ·  Zora Sage UI Kit',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.colors.foreground,
                  ),
                ),
                ZoraButton(
                  variant: ZoraButtonVariant.outline,
                  onPressed: () => setState(() => generation++),
                  child: const Text('重置交互状态'),
                ),
              ],
            ),
            _Samples(key: ValueKey(generation)),
          ],
        ),
      ),
    );
  }
}

class _Samples extends StatefulWidget {
  const _Samples({super.key});
  @override
  State<_Samples> createState() => _SamplesState();
}

class _SamplesState extends State<_Samples> {
  bool enabled = true, sync = false, approve = true, logs = false, file = true;
  String selected = '本地沙箱',
      filter = '全部事件',
      segment = '概览',
      model = 'Claude 3.7 Sonnet';
  String? picked;

  Widget _row(List<Widget> items) => Wrap(
    spacing: 10,
    runSpacing: 10,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: items,
  );

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    Widget label(String text) => Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: c.mutedForeground,
      ),
    );
    Widget group(String title, String note, List<Widget> items) => Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.low.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: c.foreground,
            ),
          ),
          label(note),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: items,
            ),
          ),
        ],
      ),
    );
    Widget pair(
      Widget a,
      Widget b, {
      Widget? third,
      int aFlex = 1,
      int bFlex = 1,
    }) => LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 860
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 20,
              children: [
                Expanded(flex: aFlex, child: a),
                Expanded(flex: bFlex, child: b),
                if (third != null) Expanded(child: third),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 20,
              children: [a, b, ?third],
            ),
    );
    Widget field(String title, Widget field) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [label(title), field],
    );
    const variants = ['主要操作', '次级填充', '描边按钮', '幽灵文本', '危险删除'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        group('1. 按钮  Buttons', '胶囊主按钮用于核心操作，次级与描边按钮用于辅助动作。禁用态透明度为 45%。', [
          pair(
            field(
              '类型变体',
              _row([
                for (final variant in ZoraButtonVariant.values)
                  ZoraButton(
                    variant: variant,
                    onPressed: () {},
                    child: Text(variants[variant.index]),
                  ),
              ]),
            ),
            field(
              '尺寸、图标与状态',
              _row([
                ZoraButton(
                  small: true,
                  onPressed: () {},
                  child: const Text('Small'),
                ),
                ZoraButton(
                  icon: const Icon(LucideIcons.plus, size: 14),
                  onPressed: () {},
                  child: const Text('带图标'),
                ),
                ZoraIconButton(
                  outlined: true,
                  icon: LucideIcons.settings,
                  tooltip: '图标按钮',
                  onPressed: () {},
                ),
                const ZoraButton(onPressed: null, child: Text('禁用状态')),
                const ZoraButton(
                  onPressed: null,
                  loading: true,
                  child: Text('执行中'),
                ),
              ]),
            ),
            aFlex: 7,
            bFlex: 6,
          ),
        ]),
        group(
          '2. 输入与表单  Inputs & Select',
          '常规输入框采用 12 像素圆角，搜索栏采用胶囊圆角，聚焦时高亮边框。',
          [
            pair(
              field(
                '默认输入框',
                const ZoraField(hint: '输入工作区名称或路径…', helper: '支持相对路径与本机目录'),
              ),
              field(
                '校验错误',
                const ZoraField(
                  initialValue: 'invalid://port-99999',
                  error: '端口号必须在 1–65535 之间',
                ),
              ),
              third: field(
                '下拉选择',
                ZoraSelect<String>(
                  options: const ['Claude 3.7 Sonnet', 'GPT-4o', 'DeepSeek R1'],
                  value: model,
                  label: (v) => v,
                  tag: (v) => switch (v) {
                    'Claude 3.7 Sonnet' => '推荐',
                    'GPT-4o' => '通用对话',
                    _ => '本地推理',
                  },
                  recommended: (v) => v == 'Claude 3.7 Sonnet',
                  onChanged: (v) => setState(() => model = v!),
                ),
              ),
            ),
            pair(
              field(
                '搜索框与禁用态',
                const Column(
                  spacing: 8,
                  children: [
                    ZoraField(kind: ZoraFieldKind.search, hint: '搜索技能、命令或文件…'),
                    ZoraField(
                      enabled: false,
                      initialValue: '只读配置 (127.0.0.1:4190)',
                    ),
                  ],
                ),
              ),
              field(
                '多行文本域',
                const ZoraField(
                  kind: ZoraFieldKind.multiline,
                  hint: '输入指令或粘贴日志，支持 Shift + Enter 换行…',
                ),
              ),
              bFlex: 2,
            ),
          ],
        ),
        pair(
          group('3. 选择控件  Controls', '使用主题主色表示选中状态。', [
            label('开关'),
            _row([
              ZoraSwitch(
                value: enabled,
                showLabel: true,
                label: enabled ? '已启用' : '已停用',
                onChanged: (v) => setState(() => enabled = v),
              ),
              ZoraSwitch(
                value: sync,
                showLabel: true,
                label: sync ? '开启' : '关闭',
                onChanged: (v) => setState(() => sync = v),
              ),
              const ZoraSwitch(
                value: false,
                label: '禁用',
                showLabel: true,
                onChanged: null,
              ),
            ]),
            label('复选框'),
            _row([
              ZoraCheckbox(
                value: approve,
                label: '自动审批',
                onChanged: (v) => setState(() => approve = v),
              ),
              ZoraCheckbox(
                value: logs,
                label: '保留日志',
                onChanged: (v) => setState(() => logs = v),
              ),
              const ZoraCheckbox(value: true, label: '锁定', onChanged: null),
            ]),
            label('单选框'),
            RadioGroup<String>(
              groupValue: selected,
              onChanged: (v) => setState(() => selected = v!),
              child: _row([
                for (final name in ['本地沙箱', '云端容器', '只读'])
                  ZoraRadio<String>(
                    value: name,
                    label: name,
                    enabled: name != '只读',
                  ),
              ]),
            ),
          ]),
          group('4. 标签与徽章  Badges & Chips', '状态徽章表达语义，筛选标签支持点击切换。', [
            label('状态徽章'),
            _row(const [
              ZoraBadge('运行正常', tone: ZoraTone.success, dot: true),
              ZoraBadge('等待审批', tone: ZoraTone.warning, dot: true),
              ZoraBadge('高风险拒绝', tone: ZoraTone.danger, dot: true),
              ZoraBadge('Tool Call', tone: ZoraTone.info),
              ZoraBadge('只读分析'),
            ]),
            Divider(height: 1, color: c.border),
            label('筛选与可移除标签'),
            _row([
              for (final name in ['全部事件', '工具调用', '人工审批'])
                ZoraFilterChip(
                  label: name,
                  selected: filter == name,
                  onTap: () => setState(() => filter = name),
                ),
              if (file)
                ZoraRemovableChip(
                  label: 'README.md',
                  onDeleted: () => setState(() => file = false),
                ),
            ]),
          ]),
        ),
        pair(
          group('5. 分段控件与标签页  Segmented & Tabs', '分段控件切换视图，下划线标签页用于局部内容分组。', [
            label('分段控制器'),
            ZoraSegments<String>(
              options: const {'概览': '概览', '参数': '参数', '日志': '日志'},
              value: segment,
              onChanged: (v) => setState(() => segment = v),
            ),
            label('下划线标签页'),
            const DefaultTabController(
              length: 3,
              child: ZoraTabs(labels: ['已安装 (4)', '待审批 (7)', '市场发现']),
            ),
          ]),
          group('6. 反馈提示与浮层  Alerts & Popover', '浮层菜单无箭头，内联提示区分信息、成功与风险。', [
            const ZoraAlert(
              '本地工作区索引已完成同步，共 18 个文件可用。',
              tone: ZoraTone.success,
              trailing: Text('100%'),
            ),
            ZoraAlert(
              '检测到高风险 Shell 命令，执行前须经人工确认。',
              tone: ZoraTone.danger,
              trailing: ZoraButton(
                small: true,
                variant: ZoraButtonVariant.danger,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('风险提示'),
                    content: const Text('这是组件预览，不会执行命令。'),
                    actions: [
                      ZoraButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('关闭'),
                      ),
                    ],
                  ),
                ),
                child: const Text('查看'),
              ),
            ),
            const ZoraProgress(label: '向量索引进度', value: .68),
            ZoraPopover<String>(
              tooltip: '打开菜单',
              onSelected: (v) => setState(() => picked = v),
              itemBuilder: (_) => [
                for (final item in const {
                  '拍照上传': LucideIcons.camera,
                  '相册选图': LucideIcons.image,
                  '选择附件': LucideIcons.paperclip,
                }.entries)
                  PopupMenuItem(
                    value: item.key,
                    height: 32,
                    child: Row(
                      spacing: 8,
                      children: [Icon(item.value, size: 14), Text(item.key)],
                    ),
                  ),
              ],
              child: ZoraMenuTrigger(
                label: picked ?? 'Popover 菜单',
                icon: LucideIcons.ellipsis,
              ),
            ),
          ]),
        ),
      ],
    );
  }
}
