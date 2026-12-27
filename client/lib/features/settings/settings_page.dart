/// Settings navigation and local form controllers. Shared model, device and
/// security state is scoped to the application container.
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../../agent_client/agent_endpoint.dart';
import '../../agent_client/agent_transport.dart';
import '../../app/connection_provider.dart';
import '../../app/language_selector.dart';
import '../../app/theme_provider.dart';
import '../../ui/shell_layout.dart';
import '../../ui/widgets/app_toast.dart';
import '../../ui/widgets/connection_status_label.dart';
import '../devices/widgets/devices_panel.dart';
import '../security/security_panel.dart';
import 'settings_providers.dart';
import 'settings_repository.dart';
import 'widgets/models_settings_panel.dart';
import 'widgets/settings_surfaces.dart';

class SettingsPage extends ConsumerStatefulWidget {
  final VoidCallback? onClose;

  const SettingsPage({super.key, this.onClose});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  String _activeTab = 'general';
  final _scrollController = ScrollController();
  String? _hoveredTab;

  late final TextEditingController _agentUrlController;

  @override
  void initState() {
    super.initState();
    _agentUrlController = TextEditingController(
      text: ref.read(connectionProvider).url,
    );
    ref.listenManual(connectionProvider, (previous, current) {
      // Keep an unsaved draft intact if another feature switches endpoints.
      if (previous?.url != current.url &&
          _agentUrlController.text == previous?.url) {
        _agentUrlController.text = current.url;
      }
      if (_activeTab == 'security' &&
          current.phase == ConnectionPhase.connected) {
        ref.read(securitySettingsProvider.notifier).fetchSecurityStatus();
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _agentUrlController.dispose();
    super.dispose();
  }

  void _changeTab(String tab) {
    if (_activeTab == tab) return;
    setState(() => _activeTab = tab);
    if (tab == 'models') {
      ref.read(modelCatalogProvider.notifier).refresh();
    } else if (tab == 'security') {
      ref.read(securitySettingsProvider.notifier).fetchSecurityStatus();
    }
  }

  Future<void> _exportAudit() async {
    final export = await ref
        .read(securitySettingsProvider.notifier)
        .requestAuditExport();
    if (mounted && export != null) await _saveAuditExport(export);
  }

  Future<void> _saveAuditExport(Map<String, dynamic> data) async {
    try {
      final bytes = Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
      );
      final path = await FilePicker.saveFile(
        dialogTitle: context.l10n.settingsExportDialog,
        fileName: 'zora-audit.json',
        bytes: bytes,
      );
      if (!mounted) return;
      if (path != null || kIsWeb) {
        AppToast.success(context, context.l10n.settingsExportSuccess);
      }
    } catch (_) {
      if (!mounted) return;
      AppToast.error(
        context,
        context.l10n.settingsExportError(context.l10n.settingsFileAccessHint),
      );
    }
  }

  Future<void> _applyAgentUrl() async {
    final draft = _agentUrlController.text;
    try {
      final url = await ref
          .read(settingsRepositoryProvider)
          .applyAgentUrl(draft);
      if (mounted && _agentUrlController.text == draft) {
        _agentUrlController.text = url;
      }
    } on EndpointSaveException {
      if (mounted) {
        AppToast.error(context, context.l10n.settingsEndpointSaveError);
      }
    } catch (_) {
      if (mounted) AppToast.error(context, context.l10n.settingsUrlError);
    }
  }

  bool get _compact => ShellLayout.isCompact(MediaQuery.sizeOf(context).width);

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final palette = SettingsSurfacePalette.of(context);

    final isModelsTab = _activeTab == 'models';
    final pane = isModelsTab
        ? Container(
            color: palette.surface,
            child: ModelsSettingsPanel(
              key: ValueKey(
                ref.watch(modelCatalogProvider.select((s) => s.scope)),
              ),
              pinnedHeader: true,
              compact: _compact,
            ),
          )
        : Container(
            color: palette.surface,
            padding: EdgeInsets.only(
              left: _compact ? 16 : 28,
              top: _compact ? 16 : 24,
              bottom: _compact ? 16 : 24,
              right: 0,
            ),
            child: _buildRightContentPane(),
          );

    if (_compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: palette.surfaceLow,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.appSettings,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.foreground,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildSettingsTabButton(
                          'general',
                          context.l10n.settingsGeneralTab,
                          icon: Icons.settings_outlined,
                          expand: false,
                          palette: palette,
                        ),
                        const SizedBox(width: 8),
                        _buildSettingsTabButton(
                          'devices',
                          context.l10n.settingsDevicesTab,
                          icon: Icons.desktop_windows_outlined,
                          expand: false,
                          palette: palette,
                        ),
                        const SizedBox(width: 8),
                        _buildSettingsTabButton(
                          'models',
                          context.l10n.settingsModelsTab,
                          icon: Icons.lightbulb_outline_rounded,
                          expand: false,
                          palette: palette,
                        ),
                        const SizedBox(width: 8),
                        _buildSettingsTabButton(
                          'security',
                          context.l10n.securityPanelTitle,
                          icon: Icons.lock_outline_rounded,
                          expand: false,
                          palette: palette,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: palette.outline.withValues(alpha: 0.7)),
          Expanded(child: pane),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 252,
          decoration: BoxDecoration(
            color: palette.surfaceLow,
            border: Border(
              right: BorderSide(color: palette.outline.withValues(alpha: 0.7)),
            ),
          ),
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showPolicyCard = constraints.maxHeight >= 360;
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final policyCardBg = isDark
                  ? palette.surfaceContainer.withValues(alpha: 0.9)
                  : Color.alphaBlend(
                      palette.surfaceVariant.withValues(alpha: 0.85),
                      palette.surfaceLow,
                    );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: Text(
                      context.l10n.settingsNavigationLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: palette.mutedForeground,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  _buildSettingsTabButton(
                    'general',
                    context.l10n.settingsGeneralNav,
                    icon: Icons.settings_outlined,
                    palette: palette,
                  ),
                  _buildSettingsTabButton(
                    'devices',
                    context.l10n.settingsDevicesNav,
                    icon: Icons.desktop_windows_outlined,
                    palette: palette,
                  ),
                  _buildSettingsTabButton(
                    'models',
                    context.l10n.settingsModelsNav,
                    icon: Icons.lightbulb_outline_rounded,
                    palette: palette,
                  ),
                  _buildSettingsTabButton(
                    'security',
                    context.l10n.settingsSecurityNav,
                    icon: Icons.lock_outline_rounded,
                    palette: palette,
                  ),
                  if (showPolicyCard) ...[
                    const Spacer(),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: policyCardBg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.settingsPrivacyTitle,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                              color: palette.foreground,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            context.l10n.settingsPrivacyHint,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.4,
                              color: palette.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        Expanded(child: pane),
      ],
    );
  }

  Widget _buildSettingsTabButton(
    String tab,
    String label, {
    required IconData icon,
    required SettingsSurfacePalette palette,
    bool expand = true,
  }) {
    final isSelected = _activeTab == tab;
    final hoverBase = palette.surfaceContainer;
    final bg = isSelected
        ? palette.primaryContainer
        : _hoveredTab == tab
        ? hoverBase
        : hoverBase.withValues(alpha: 0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredTab = tab),
      onExit: (_) => setState(() => _hoveredTab = null),
      child: GestureDetector(
        onTap: () => _changeTab(tab),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          width: expand ? double.infinity : null,
          margin: EdgeInsets.symmetric(vertical: expand ? 2 : 0),
          padding: EdgeInsets.symmetric(
            horizontal: expand ? 14 : 12,
            vertical: expand ? 10 : 7,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: expand ? 16 : 14,
                color: isSelected ? palette.primary : palette.mutedForeground,
              ),
              SizedBox(width: expand ? 10 : 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: expand ? 13 : 12,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected
                        ? palette.foreground
                        : palette.mutedForeground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRightContentPane() {
    Widget content;
    switch (_activeTab) {
      case 'general':
        content = _buildGeneralSettings();
        break;
      case 'devices':
        content = _buildDevicesSettings();
        break;
      case 'models':
        content = const ModelsSettingsPanel();
        break;
      case 'security':
        final security = ref.watch(securitySettingsProvider);
        final actions = ref.read(securitySettingsProvider.notifier);
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (security.error case final message?)
              Text(
                message,
                style: TextStyle(
                  color: ShadTheme.of(context).colorScheme.destructive,
                ),
              ),
            SecurityPanel(
              killEngaged: security.killEngaged,
              denylist: security.denylist,
              allowlist: security.allowlist,
              loading: security.loading,
              exporting: security.exporting,
              onToggleKill: actions.setKillSwitch,
              onExport: _exportAudit,
            ),
          ],
        );
        break;
      default:
        content = const SizedBox.shrink();
    }

    final theme = ShadTheme.of(context);
    return RawScrollbar(
      controller: _scrollController,
      thumbColor: theme.colorScheme.mutedForeground.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? 0.45 : 0.65,
      ),
      thickness: 6.0,
      radius: const Radius.circular(3.0),
      padding: const EdgeInsets.only(right: 2.0),
      interactive: true,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          controller: _scrollController,
          clipBehavior: Clip.none,
          padding: EdgeInsets.only(right: _compact ? 16.0 : 28.0),
          child: content,
        ),
      ),
    );
  }

  Widget _buildGeneralSettings() {
    final theme = ShadTheme.of(context);
    final headerTextColor = theme.colorScheme.foreground;
    final mutedTextColor = theme.colorScheme.mutedForeground;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.settingsGeneralTitle,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.settingsGeneralHint,
          style: TextStyle(fontSize: 12, color: mutedTextColor),
        ),
        const SizedBox(height: 24),
        const LanguageSelector(),
        const SizedBox(height: 24),
        Text(
          context.l10n.settingsAgentUrl,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.settingsAgentUrlHelp,
          style: TextStyle(fontSize: 11, color: mutedTextColor),
        ),
        const SizedBox(height: 8),
        ZoraField(
          controller: _agentUrlController,
          hint: AgentEndpoint.defaultUrl(),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            ZoraButton(
              small: true,
              onPressed: _applyAgentUrl,
              child: Text(context.l10n.settingsReconnect),
            ),
            const SizedBox(width: 12),
            const Expanded(child: ConnectionStatusLabel()),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.settingsDynamicColors,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: headerTextColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.settingsDynamicColorsHint,
                    style: TextStyle(fontSize: 11, color: mutedTextColor),
                  ),
                ],
              ),
            ),
            Consumer(
              builder: (context, ref, child) {
                final enabled = ref.watch(
                  themeSettingsProvider.select((theme) => theme.useMaterialYou),
                );
                return ZoraSwitch(
                  label: context.l10n.settingsDynamicTheme,
                  value: enabled,
                  onChanged: (value) => ref
                      .read(themeSettingsProvider.notifier)
                      .setMaterialYou(value),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          context.l10n.settingsDynamicTheme,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.settingsDynamicImageHint,
          style: TextStyle(fontSize: 11, color: mutedTextColor),
        ),
        const SizedBox(height: 12),
        Consumer(
          builder: (context, ref, child) {
            final imagePath = ref.watch(
              themeSettingsProvider.select((theme) => theme.image?.path),
            );
            final hasImage = imagePath != null && imagePath.isNotEmpty;
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.muted,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.colorScheme.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      hasImage
                          ? context.l10n.settingsSelectedImage(
                              imagePath.split('/').last,
                            )
                          : context.l10n.settingsNoImage,
                      style: TextStyle(
                        fontSize: 12,
                        color: hasImage ? headerTextColor : mutedTextColor,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (hasImage) ...[
                    ZoraButton(
                      small: true,
                      variant: ZoraButtonVariant.outline,
                      onPressed: () {
                        ref.read(themeSettingsProvider.notifier).clearImage();
                      },
                      child: Text(context.l10n.settingsClearImage),
                    ),
                    const SizedBox(width: 8),
                  ],
                  ZoraButton(
                    small: true,
                    onPressed: () async {
                      try {
                        final result = await FilePicker.pickFiles(
                          type: FileType.image,
                        );
                        final path = result?.files.single.path;
                        if (path == null || !context.mounted) return;

                        final outcome = await ref
                            .read(themeSettingsProvider.notifier)
                            .selectImage(path);
                        if (!context.mounted ||
                            outcome == ThemeImageResult.superseded) {
                          return;
                        }
                        if (outcome == ThemeImageResult.applied) {
                          AppToast.success(
                            context,
                            context.l10n.settingsThemeUpdated,
                          );
                        } else {
                          AppToast.error(
                            context,
                            context.l10n.settingsThemeError,
                          );
                        }
                      } catch (e) {
                        if (kDebugMode) {
                          print('Error picking wallpaper: $e');
                        }
                        if (context.mounted) {
                          AppToast.error(
                            context,
                            context.l10n.settingsImageSelectionFailed(
                              context.l10n.settingsFileAccessHint,
                            ),
                          );
                        }
                      }
                    },
                    child: Text(context.l10n.settingsSelectImage),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildDevicesSettings() {
    return const DevicesPanel();
  }
}
