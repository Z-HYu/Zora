import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme.dart';
import 'components.dart';

@Preview(name: 'Desktop', group: 'Zora Sage', size: Size(1024, 1435))
Widget desktopComponents() => _preview(ThemeMode.light);

@Preview(name: 'Compact dark', group: 'Zora Sage', size: Size(390, 844))
Widget compactComponents() => _preview(ThemeMode.dark);

Widget _preview(ThemeMode mode) => ShadApp(
  debugShowCheckedModeBanner: false,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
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
                  context.l10n.galleryTitle,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.colors.foreground,
                  ),
                ),
                ZoraButton(
                  variant: ZoraButtonVariant.outline,
                  onPressed: () => setState(() => generation++),
                  child: Text(context.l10n.galleryReset),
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
  String selected = 'local',
      filter = 'all',
      segment = 'overview',
      model = 'Claude 3.7 Sonnet';
  String? picked;
  double iconSize = 20;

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
    final strings = context.l10n;
    final spaces = {
      'local': strings.galleryLocal,
      'cloud': strings.galleryCloud,
      'readOnly': strings.galleryReadOnly,
    };
    final filters = {
      'all': strings.galleryAll,
      'tool': strings.galleryTool,
      'approval': strings.galleryApproval,
    };
    final menu = {
      'camera': (strings.galleryCamera, LucideIcons.camera),
      'photos': (strings.galleryPhotos, LucideIcons.image),
      'attachment': (strings.galleryAttachment, LucideIcons.paperclip),
    };
    final variants = [
      strings.galleryPrimary,
      strings.gallerySecondary,
      strings.galleryOutline,
      strings.galleryGhost,
      strings.galleryDanger,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        group(strings.galleryButtons, strings.galleryButtonsHint, [
          pair(
            field(
              strings.galleryVariants,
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
              strings.gallerySizes,
              _row([
                ZoraButton(
                  small: true,
                  onPressed: () {},
                  child: Text(strings.gallerySmall),
                ),
                ZoraButton(
                  icon: const Icon(LucideIcons.plus, size: 14),
                  onPressed: () {},
                  child: Text(strings.galleryWithIcon),
                ),
                ZoraIconButton(
                  outlined: true,
                  icon: LucideIcons.settings,
                  tooltip: strings.galleryIconButton,
                  onPressed: () {},
                ),
                ZoraButton(
                  onPressed: null,
                  child: Text(strings.galleryInactive),
                ),
                ZoraButton(
                  onPressed: null,
                  loading: true,
                  child: Text(strings.runExecuting),
                ),
              ]),
            ),
            aFlex: 7,
            bFlex: 6,
          ),
        ]),
        group(strings.galleryInputs, strings.galleryInputsHint, [
          pair(
            field(
              strings.galleryInput,
              ZoraField(
                hint: strings.galleryWorkspace,
                helper: strings.galleryPathHint,
              ),
            ),
            field(
              strings.galleryValidation,
              ZoraField(
                initialValue: 'invalid://port-99999',
                error: strings.galleryPort,
              ),
            ),
            third: field(
              strings.galleryDropdown,
              ZoraSelect<String>(
                options: const ['Claude 3.7 Sonnet', 'GPT-4o', 'DeepSeek R1'],
                value: model,
                label: (v) => v,
                tag: (v) => switch (v) {
                  'Claude 3.7 Sonnet' => strings.galleryRecommended,
                  'GPT-4o' => strings.galleryGeneral,
                  _ => strings.galleryInference,
                },
                recommended: (v) => v == 'Claude 3.7 Sonnet',
                onChanged: (v) => setState(() => model = v!),
              ),
            ),
          ),
          pair(
            field(
              strings.gallerySearchLabel,
              Column(
                spacing: 8,
                children: [
                  ZoraField(
                    kind: ZoraFieldKind.search,
                    hint: strings.gallerySearch,
                  ),
                  ZoraField(
                    enabled: false,
                    initialValue: strings.galleryReadOnlyConfig,
                  ),
                ],
              ),
            ),
            field(
              strings.galleryMultiline,
              ZoraField(
                kind: ZoraFieldKind.multiline,
                hint: strings.galleryMultilineHint,
              ),
            ),
            bFlex: 2,
          ),
        ]),
        pair(
          group(strings.galleryControls, strings.galleryControlsHint, [
            label(strings.gallerySwitch),
            _row([
              ZoraSwitch(
                value: enabled,
                showLabel: true,
                label: enabled ? strings.skillEnabled : strings.skillDisabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
              ZoraSwitch(
                value: sync,
                showLabel: true,
                label: sync
                    ? strings.settingsParamOn
                    : strings.settingsParamOff,
                onChanged: (v) => setState(() => sync = v),
              ),
              ZoraSwitch(
                value: false,
                label: strings.galleryDisabled,
                showLabel: true,
                onChanged: null,
              ),
            ]),
            label(strings.galleryCheckbox),
            _row([
              ZoraCheckbox(
                value: approve,
                label: strings.galleryAutoApprove,
                onChanged: (v) => setState(() => approve = v),
              ),
              ZoraCheckbox(
                value: logs,
                label: strings.galleryKeepLogs,
                onChanged: (v) => setState(() => logs = v),
              ),
              ZoraCheckbox(
                value: true,
                label: strings.galleryLocked,
                onChanged: null,
              ),
            ]),
            label(strings.galleryRadio),
            RadioGroup<String>(
              groupValue: selected,
              onChanged: (v) => setState(() => selected = v!),
              child: _row([
                for (final name in spaces.keys)
                  ZoraRadio<String>(
                    value: name,
                    label: spaces[name]!,
                    enabled: name != 'readOnly',
                  ),
              ]),
            ),
          ]),
          group(strings.galleryBadges, strings.galleryBadgesHint, [
            label(strings.galleryStatus),
            _row([
              ZoraBadge(
                strings.galleryNormal,
                tone: ZoraTone.success,
                dot: true,
              ),
              ZoraBadge(
                strings.runWaitingApproval,
                tone: ZoraTone.warning,
                dot: true,
              ),
              ZoraBadge(
                strings.galleryRejected,
                tone: ZoraTone.danger,
                dot: true,
              ),
              ZoraBadge(strings.galleryTool, tone: ZoraTone.info),
              ZoraBadge(strings.galleryAnalysis),
            ]),
            Divider(height: 1, color: c.border),
            label(strings.galleryChips),
            _row([
              for (final name in filters.keys)
                ZoraFilterChip(
                  label: filters[name]!,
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
          group(strings.galleryTabs, strings.galleryTabsHint, [
            label(strings.gallerySegments),
            ZoraSegments<String>(
              options: {
                'overview': strings.galleryOverview,
                'parameters': strings.galleryParameters,
                'logs': strings.galleryLogs,
              },
              value: segment,
              onChanged: (v) => setState(() => segment = v),
            ),
            label(strings.galleryUnderlined),
            DefaultTabController(
              length: 3,
              child: ZoraTabs(
                labels: [
                  strings.galleryInstalled,
                  strings.galleryPending,
                  strings.galleryDiscover,
                ],
              ),
            ),
          ]),
          group(strings.galleryAlerts, strings.galleryAlertsHint, [
            ZoraAlert(
              strings.galleryIndexed,
              tone: ZoraTone.success,
              trailing: Text('100%'),
            ),
            ZoraAlert(
              strings.galleryConfirmation,
              tone: ZoraTone.danger,
              trailing: ZoraButton(
                small: true,
                variant: ZoraButtonVariant.danger,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(ctx.l10n.galleryRisk),
                    content: Text(ctx.l10n.galleryPreview),
                    actions: [
                      ZoraButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(ctx.l10n.runClose),
                      ),
                    ],
                  ),
                ),
                child: Text(strings.galleryView),
              ),
            ),
            ZoraProgress(label: strings.galleryProgress, value: .68),
            ZoraPopover<String>(
              tooltip: strings.galleryOpenMenu,
              onSelected: (v) => setState(() => picked = v),
              itemBuilder: (_) => [
                for (final item in menu.entries)
                  PopupMenuItem(
                    value: item.key,
                    height: 32,
                    child: Row(
                      spacing: 8,
                      children: [
                        Icon(item.value.$2, size: 14),
                        Text(item.value.$1),
                      ],
                    ),
                  ),
              ],
              child: ZoraMenuTrigger(
                label: menu[picked]?.$1 ?? strings.galleryMenu,
                icon: LucideIcons.ellipsis,
              ),
            ),
          ]),
        ),
        group(strings.galleryIcons, strings.galleryIconsHint, [
          ZoraSegments<double>(
            options: {16: '16 px', 20: '20 px', 24: '24 px'},
            value: iconSize,
            onChanged: (size) => setState(() => iconSize = size),
          ),
          _row([
            for (final icon in ZoraIcons.values)
              Tooltip(
                message: 'ZoraIcons.${icon.name}',
                child: SizedBox.square(
                  dimension: 36,
                  child: ZoraIcon(icon, size: iconSize, color: c.primary),
                ),
              ),
          ]),
        ]),
      ],
    );
  }
}
