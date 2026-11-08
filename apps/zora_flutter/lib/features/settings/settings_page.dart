/// 设置页（View）：模型、主题、Material You 等。
///
/// # 本文件包含
/// - Tab / 表单 UI；状态与模型列表经 [SettingsViewModel]
///
/// # 同目录
/// - `settings_view_model.dart`
/// - `settings_repository.dart`（model.list / add / activate / delete）
///
/// # 未来扩展
/// - 隐私模式默认值、Agent 地址：写入 settings store，Composer/Client 读取
/// - 主题相关 notifier 从 main 注入，减少对 `main.dart` 的直接依赖
/// - 新设置分区用 Tab，逻辑放 VM，勿堆进 app_shell
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../main.dart';
import '../../ui/widgets/app_toast.dart';
import 'settings_view_model.dart';

class SettingsPage extends StatefulWidget {
  final VoidCallback onClose;
  final SettingsViewModel? viewModel;

  const SettingsPage({
    super.key,
    required this.onClose,
    this.viewModel,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final SettingsViewModel _viewModel;
  final _scrollController = ScrollController();
  String? _hoveredTab;

  final _hostnameController = TextEditingController(text: 'Zora-Redesign-Macbook');
  final _portController = TextEditingController(text: '8080');

  String? _selectedProvider;
  /// When non-null, form is editing this stored model id.
  String? _editingModelId;
  final _nameController = TextEditingController();
  final _endpointController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelIdController = TextEditingController();

  /// UI label → (provider enum, endpoint, modelId)
  static const Map<String, ({String provider, String endpoint, String modelId})>
      _providerPresets = {
    'OpenAI': (
      provider: 'openai',
      endpoint: 'https://api.openai.com/v1',
      modelId: 'gpt-4o',
    ),
    'Anthropic': (
      provider: 'anthropic',
      endpoint: 'https://api.anthropic.com',
      modelId: 'claude-3-5-sonnet-20240620',
    ),
    'Gemini': (
      provider: 'gemini',
      endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai',
      modelId: 'gemini-2.5-flash',
    ),
    'DeepSeek': (
      provider: 'deepseek',
      endpoint: 'https://api.deepseek.com/v1',
      modelId: 'deepseek-chat',
    ),
    '智谱 GLM': (
      provider: 'zhipu',
      endpoint: 'https://open.bigmodel.cn/api/paas/v4',
      modelId: 'glm-4-flash',
    ),
    '通义千问': (
      provider: 'qwen',
      endpoint: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      modelId: 'qwen-plus',
    ),
    'Kimi': (
      provider: 'moonshot',
      endpoint: 'https://api.moonshot.cn/v1',
      modelId: 'moonshot-v1-8k',
    ),
    'MiniMax': (
      provider: 'minimax',
      endpoint: 'https://api.minimax.chat/v1',
      modelId: 'abab6.5s-chat',
    ),
    'Ollama': (
      provider: 'ollama',
      endpoint: 'http://localhost:11434/v1',
      modelId: 'llama3',
    ),
    'LM Studio': (
      provider: 'openai_compatible',
      endpoint: 'http://localhost:1234/v1',
      modelId: 'meta-llama-3-8b-instruct',
    ),
  };

  String _providerKeyForUi(String? label) {
    if (label == null) return 'openai_compatible';
    if (label == 'Custom') return 'custom';
    return _providerPresets[label]?.provider ?? 'openai_compatible';
  }

  @override
  void initState() {
    super.initState();
    _viewModel = widget.viewModel ?? SettingsViewModel();
    _viewModel.addListener(_onViewModelChanged);
    for (final c in [
      _nameController,
      _endpointController,
      _apiKeyController,
      _modelIdController,
    ]) {
      c.addListener(_onFormChanged);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _nameController,
      _endpointController,
      _apiKeyController,
      _modelIdController,
    ]) {
      c.removeListener(_onFormChanged);
    }
    _scrollController.dispose();
    _viewModel.removeListener(_onViewModelChanged);
    if (widget.viewModel == null) {
      _viewModel.dispose();
    }
    _hostnameController.dispose();
    _portController.dispose();
    _nameController.dispose();
    _endpointController.dispose();
    _apiKeyController.dispose();
    _modelIdController.dispose();
    super.dispose();
  }

  void _onViewModelChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onFormChanged() {
    _viewModel.invalidateProbe();
  }

  /// Map stored provider enum / endpoint / name → UI preset label.
  String? _uiLabelForProvider({
    String? provider,
    String? endpoint,
    String? name,
  }) {
    final p = (provider ?? '').trim().toLowerCase().replaceAll('-', '_');
    if (p.isEmpty || p == 'custom' || p == 'openai_compatible') {
      // Fall back: match endpoint host or display name to a preset.
      final ep = (endpoint ?? '').toLowerCase();
      final n = (name ?? '').toLowerCase();
      for (final e in _providerPresets.entries) {
        final presetHost = Uri.tryParse(e.value.endpoint)?.host ?? '';
        if (presetHost.isNotEmpty && ep.contains(presetHost)) {
          return e.key;
        }
        if (n == e.key.toLowerCase() || n.contains(e.value.provider)) {
          return e.key;
        }
      }
      return 'Custom';
    }
    for (final e in _providerPresets.entries) {
      if (e.value.provider == p || e.value.provider.toLowerCase() == p) {
        return e.key;
      }
    }
    return 'Custom';
  }

  void _beginEditModel(Map model) {
    final id = model['id']?.toString();
    if (id == null || model['type'] == 'mock') return;
    final provider = model['provider']?.toString();
    final endpoint = model['endpoint']?.toString() ?? '';
    final name = model['name']?.toString() ?? '';
    final label = _uiLabelForProvider(
      provider: provider,
      endpoint: endpoint,
      name: name,
    );
    setState(() {
      _editingModelId = id;
      _selectedProvider = label;
      // Keep stored display name (not overwrite with preset label).
      _nameController.text = name;
      _endpointController.text = endpoint;
      _modelIdController.text =
          (model['modelId'] ?? model['model_id'])?.toString() ?? '';
      _apiKeyController.clear();
    });
    _viewModel.invalidateProbe();
  }

  void _cancelEdit() {
    setState(() {
      _editingModelId = null;
      _selectedProvider = null;
      _nameController.clear();
      _endpointController.clear();
      _modelIdController.clear();
      _apiKeyController.clear();
    });
    _viewModel.invalidateProbe();
  }

  void _testModel() {
    final name = _selectedProvider == 'Custom'
        ? _nameController.text.trim()
        : (_selectedProvider ?? 'Custom');
    final endpoint = _endpointController.text.trim();
    final apiKey = _apiKeyController.text.trim();
    final modelId = _modelIdController.text.trim();
    final provider = _providerKeyForUi(_selectedProvider);
    final editing = _editingModelId;

    if (name.isEmpty || endpoint.isEmpty || modelId.isEmpty) {
      AppToast.info(context, '请填写名称、接口地址与模型 ID。');
      return;
    }
    if (provider != 'mock' && apiKey.isEmpty && editing == null) {
      AppToast.info(context, '请填写 API Key。');
      return;
    }

    _viewModel.testModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      provider: provider,
      existingId: editing,
    );
  }

  void _submitModel() {
    final name = _selectedProvider == 'Custom'
        ? _nameController.text.trim()
        : (_selectedProvider ?? 'Custom');
    final endpoint = _endpointController.text.trim();
    final apiKey = _apiKeyController.text.trim();
    final modelId = _modelIdController.text.trim();
    final provider = _providerKeyForUi(_selectedProvider);
    final editing = _editingModelId;

    if (name.isEmpty || endpoint.isEmpty || modelId.isEmpty) {
      AppToast.info(context, '请填写所有必要字段。');
      return;
    }
    if (!_viewModel.testPassed || _viewModel.probeId == null) {
      AppToast.info(
        context,
        editing != null ? '请先点击「测试」并通过后再保存。' : '请先点击「测试」并通过后再添加。',
      );
      return;
    }

    if (editing != null) {
      _viewModel.updateModel(
        id: editing,
        name: name,
        endpoint: endpoint,
        apiKey: apiKey,
        modelId: modelId,
        provider: provider,
      );
      AppToast.loading(context, '正在保存模型 "$name"...');
      _cancelEdit();
    } else {
      _viewModel.addModel(
        name: name,
        endpoint: endpoint,
        apiKey: apiKey,
        modelId: modelId,
        provider: provider,
      );
      AppToast.loading(context, '正在添加模型 "$name"...');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final sidebarBg = theme.colorScheme.card;
    final contentBg = theme.colorScheme.background;
    final borderColor = theme.colorScheme.border;
    final mutedTextColor = theme.colorScheme.mutedForeground;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left settings menu tabs
        Container(
          width: 180,
          decoration: BoxDecoration(
            color: sidebarBg,
            border: Border(right: BorderSide(color: borderColor)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '设置目录',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: mutedTextColor,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              _buildSettingsTabButton('general', '常规设置'),
              _buildSettingsTabButton('devices', '设备管理 (Devices)'),
              _buildSettingsTabButton('models', '模型大脑 (Models)'),
            ],
          ),
        ),

        // Right settings detailed panel
        Expanded(
          child: Container(
            color: contentBg,
            padding: const EdgeInsets.only(left: 32, top: 24, bottom: 24, right: 0),
            child: _buildRightContentPane(),
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTabButton(String tab, String label) {
    final isSelected = _viewModel.activeTab == tab;
    final theme = ShadTheme.of(context);
    final selectedBg = theme.colorScheme.accent;
    final activeTextColor = theme.colorScheme.foreground;
    final inactiveTextColor = theme.colorScheme.mutedForeground;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredTab = tab),
      onExit: (_) => setState(() => _hoveredTab = null),
      child: GestureDetector(
        onTap: () {
          _viewModel.changeTab(tab);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? selectedBg
                : (_hoveredTab == tab
                    ? selectedBg.withOpacity(0.7)
                    : selectedBg.withOpacity(0.0)),
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? activeTextColor : inactiveTextColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRightContentPane() {
    Widget content;
    switch (_viewModel.activeTab) {
      case 'general':
        content = _buildGeneralSettings();
        break;
      case 'devices':
        content = _buildDevicesSettings();
        break;
      case 'models':
        content = _buildModelsSettings();
        break;
      default:
        content = const SizedBox.shrink();
    }

    final theme = ShadTheme.of(context);
    return RawScrollbar(
      controller: _scrollController,
      thumbColor: theme.colorScheme.mutedForeground.withOpacity(
        Theme.of(context).brightness == Brightness.dark ? 0.45 : 0.65,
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
          padding: const EdgeInsets.only(right: 32.0),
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
          '通用常规设置',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '设定本地 Zora Node 的端口、工作沙盒及安全防护。',
          style: TextStyle(fontSize: 12, color: mutedTextColor),
        ),
        const SizedBox(height: 32),
        Text(
          'Node 自定义主机名',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 8),
        ShadInput(controller: _hostnameController),
        const SizedBox(height: 24),
        Text(
          'Flutter API 连接监听端口',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 8),
        ShadInput(controller: _portController),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '启用 Material You 动态配色',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: headerTextColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '开启后将融合系统主题色或您上传的本地图片取色，关闭则回退至纯净的黑白配色。',
                    style: TextStyle(fontSize: 11, color: mutedTextColor),
                  ),
                ],
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: useMaterialYouNotifier,
              builder: (context, enabled, child) {
                return ShadSwitch(
                  value: enabled,
                  onChanged: (val) => useMaterialYouNotifier.value = val,
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Material You 动态主题取色',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '上传本地图片，系统会自动分析并提取其中的颜色，调和生成专属于您的 Zora 主题强调色。',
          style: TextStyle(fontSize: 11, color: mutedTextColor),
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder<String?>(
          valueListenable: userSelectedImagePathNotifier,
          builder: (context, imagePath, child) {
            final hasImage = imagePath != null && imagePath.isNotEmpty;
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.muted,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: theme.colorScheme.border,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      hasImage ? '已选图片: ${imagePath.split('/').last}' : '尚未选择图片（使用系统或默认主题）',
                      style: TextStyle(
                        fontSize: 12,
                        color: hasImage ? headerTextColor : mutedTextColor,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (hasImage) ...[
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () {
                        clearMaterialYouImage();
                      },
                      child: const Text('清除'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  ShadButton(
                    size: ShadButtonSize.sm,
                    onPressed: () async {
                      try {
                        final result = await FilePicker.pickFiles(
                          type: FileType.image,
                        );
                        final path = result?.files.single.path;
                        if (path == null) return;

                        final ok = await applyMaterialYouFromImagePath(path);
                        if (!context.mounted) return;
                        if (ok) {
                          // 确保取色结果能立刻生效
                          if (!useMaterialYouNotifier.value) {
                            useMaterialYouNotifier.value = true;
                          }
                          AppToast.success(context, '已根据图片更新主题配色');
                        } else {
                          AppToast.error(context, '无法从该图片提取配色，请换一张试试');
                        }
                      } catch (e) {
                        if (kDebugMode) {
                          print('Error picking wallpaper: $e');
                        }
                        if (context.mounted) {
                          AppToast.error(context, '选择图片失败: $e');
                        }
                      }
                    },
                    child: const Text('选择图片'),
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
    final theme = ShadTheme.of(context);
    final headerTextColor = theme.colorScheme.foreground;
    final mutedTextColor = theme.colorScheme.mutedForeground;
    final borderColor = theme.colorScheme.border;
    final cardBg = theme.colorScheme.card;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '本地与多终端边缘设备',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '此处聚合了连通在同一局域网下的智能终端，Agent 可以通过通道操作设备。',
          style: TextStyle(fontSize: 12, color: mutedTextColor),
        ),
        const SizedBox(height: 32),

        // Host card (Online)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Icon(
                Icons.laptop,
                color: theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MacBook Pro Host (当前物理端)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: headerTextColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '127.0.0.1 (本地)',
                      style: TextStyle(fontSize: 11, color: mutedTextColor),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '在线',
                  style: TextStyle(
                    color: Colors.green,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Companion Mobile card (Offline)
        Opacity(
          opacity: 0.5,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Icon(Icons.smartphone, color: mutedTextColor, size: 20),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Companion Mobile iPad',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: headerTextColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '192.168.1.102',
                        style: TextStyle(fontSize: 11, color: mutedTextColor),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: mutedTextColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '离线',
                    style: TextStyle(
                      color: mutedTextColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModelCard(
    Map<String, dynamic> model, {
    required ShadThemeData theme,
    required Color headerTextColor,
    required Color mutedTextColor,
    required Color borderColor,
    required Color cardBg,
  }) {
    final isActive = model['isActive'] == 1;
    final isMock = model['type'] == 'mock';
    final name = model['name']?.toString() ?? '未命名';
    final endpoint = model['endpoint']?.toString() ?? '—';
    final modelId =
        (model['modelId'] ?? model['model_id'])?.toString() ?? '—';
    final provider = model['provider']?.toString();
    final primary = theme.colorScheme.primary;
    final isEditing = _editingModelId == model['id']?.toString();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: isActive
            ? primary.withValues(alpha: 0.04)
            : isEditing
                ? mutedTextColor.withValues(alpha: 0.04)
                : cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive
              ? primary.withValues(alpha: 0.45)
              : isEditing
                  ? primary.withValues(alpha: 0.25)
                  : borderColor.withValues(alpha: 0.85),
          width: isActive ? 1.5 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isActive
                  ? primary.withValues(alpha: 0.12)
                  : mutedTextColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isMock ? Icons.memory_rounded : Icons.cloud_outlined,
              size: 20,
              color: isActive ? primary : mutedTextColor,
            ),
          ),
          const SizedBox(width: 12),
          // Text block
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: headerTextColor,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusPill(
                      label: isActive ? '使用中' : '未启用',
                      active: isActive,
                      activeColor: primary,
                      mutedColor: mutedTextColor,
                    ),
                    if (provider != null && provider.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _StatusPill(
                        label: provider,
                        active: false,
                        activeColor: primary,
                        mutedColor: mutedTextColor,
                        subtle: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                _MetaLine(
                  icon: Icons.link_rounded,
                  label: '端点',
                  value: endpoint,
                  muted: mutedTextColor,
                ),
                const SizedBox(height: 4),
                _MetaLine(
                  icon: Icons.tag_rounded,
                  label: '模型',
                  value: modelId,
                  muted: mutedTextColor,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Actions
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isActive)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () {
                        _viewModel.activateModel(model['id'] as String);
                      },
                      child: const Text('启用'),
                    ),
                  ),
                ),
              if (!isMock) ...[
                _IconAction(
                  icon: Icons.edit_outlined,
                  tooltip: '编辑',
                  color: mutedTextColor,
                  onTap: () => _beginEditModel(model),
                ),
                _IconAction(
                  icon: Icons.delete_outline_rounded,
                  tooltip: '删除',
                  color: theme.colorScheme.destructive,
                  onTap: () {
                    _viewModel.deleteModel(model['id'] as String);
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModelsSettings() {
    final theme = ShadTheme.of(context);
    final headerTextColor = theme.colorScheme.foreground;
    final mutedTextColor = theme.colorScheme.mutedForeground;
    final borderColor = theme.colorScheme.border;
    final cardBg = theme.colorScheme.card;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'LLM 智能体规划器大脑',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '配置您本地或云端计算大模型的接入与优先级。',
          style: TextStyle(fontSize: 12, color: mutedTextColor),
        ),
        const SizedBox(height: 24),

        // Model list
        _viewModel.isLoadingModels
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : Column(
                children: _viewModel.models
                    .map(
                      (model) => _buildModelCard(
                        Map<String, dynamic>.from(model as Map),
                        theme: theme,
                        headerTextColor: headerTextColor,
                        mutedTextColor: mutedTextColor,
                        borderColor: borderColor,
                        cardBg: cardBg,
                      ),
                    )
                    .toList(),
              ),

        const Divider(height: 48),

        // Cloud Endpoint form (add / edit)
        Row(
          children: [
            Expanded(
              child: Text(
                _editingModelId != null ? '编辑模型' : '注册新云端模型',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: headerTextColor,
                ),
              ),
            ),
            if (_editingModelId != null)
              TextButton(
                onPressed: _cancelEdit,
                child: Text(
                  '取消编辑',
                  style: TextStyle(fontSize: 12, color: mutedTextColor),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),

        Text(
          '模型服务商 (Provider)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: mutedTextColor,
          ),
        ),
        const SizedBox(height: 6),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: SizedBox(
            width: double.infinity,
            child: ShadSelect<String>(
              // Rebuild when edit fills provider — ShadSelect only reads initialValue once.
              key: ValueKey(
                'provider_select_${_editingModelId ?? 'new'}_$_selectedProvider',
              ),
              placeholder: const Text('选择服务商'),
              initialValue: _selectedProvider,
              options: [
                ..._providerPresets.keys.map(
                  (key) => ShadOption(value: key, child: Text(key)),
                ),
                const ShadOption(
                  value: 'Custom',
                  child: Text('Custom (OpenAI Compatible)'),
                ),
              ],
              selectedOptionBuilder: (context, value) => Text(value),
              onChanged: (value) {
                setState(() {
                  _selectedProvider = value;
                  // When editing, only change preset defaults if user picks a new vendor
                  // and fields were empty; always apply preset endpoints for new models.
                  if (value != null && value != 'Custom') {
                    final preset = _providerPresets[value];
                    if (preset != null) {
                      if (_editingModelId == null) {
                        _nameController.text = value;
                        _endpointController.text = preset.endpoint;
                        _modelIdController.text = preset.modelId;
                      } else {
                        // Edit mode: update provider mapping only; keep user's endpoint/model
                        // unless they were empty.
                        if (_nameController.text.trim().isEmpty) {
                          _nameController.text = value;
                        }
                      }
                    }
                  } else if (_editingModelId == null) {
                    _nameController.clear();
                    _endpointController.clear();
                    _modelIdController.clear();
                  }
                });
                _viewModel.invalidateProbe();
              },
            ),
          ),
        ),
        const SizedBox(height: 16),

        if (_selectedProvider == 'Custom') ...[
          Text(
            '自定义服务商名称',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: mutedTextColor,
            ),
          ),
          const SizedBox(height: 6),
          ShadInput(
            controller: _nameController,
            placeholder: const Text('例如: My Custom LLM'),
          ),
          const SizedBox(height: 16),
        ],

        Text(
          '接口地址 (Base URL)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: mutedTextColor,
          ),
        ),
        const SizedBox(height: 6),
        ShadInput(
          controller: _endpointController,
          placeholder: const Text('https://api.deepseek.com/v1'),
        ),
        const SizedBox(height: 16),

        Text(
          'API 密钥 (API Key)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: mutedTextColor,
          ),
        ),
        const SizedBox(height: 6),
        ShadInput(
          controller: _apiKeyController,
          placeholder: Text(
            _editingModelId != null ? '留空则保持原密钥（测试时用已存密钥）' : 'sk-...',
          ),
          obscureText: true,
        ),
        const SizedBox(height: 16),

        Text(
          '模型标识 (Model ID)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: mutedTextColor,
          ),
        ),
        const SizedBox(height: 6),
        ShadInput(
          controller: _modelIdController,
          placeholder: const Text('deepseek-chat'),
        ),
        const SizedBox(height: 16),

        if (_viewModel.testMessage != null) ...[
          Text(
            _viewModel.testMessage!,
            style: TextStyle(
              fontSize: 12,
              color: _viewModel.testPassed
                  ? const Color(0xFF10B981)
                  : theme.colorScheme.destructive,
            ),
          ),
          const SizedBox(height: 12),
        ],

        Row(
          children: [
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: ShadButton.outline(
                  onPressed: _viewModel.isTesting ? null : _testModel,
                  child: Text(_viewModel.isTesting ? '测试中…' : '测试连接与能力'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: ShadButton(
                  onPressed:
                      _viewModel.testPassed && !_viewModel.isTesting
                          ? _submitModel
                          : null,
                  child: Text(_editingModelId != null ? '保存修改' : '添加模型'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final Color mutedColor;
  final bool subtle;

  const _StatusPill({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.mutedColor,
    this.subtle = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active
        ? activeColor
        : subtle
            ? mutedColor.withValues(alpha: 0.85)
            : mutedColor;
    final bg = active
        ? activeColor.withValues(alpha: 0.12)
        : mutedColor.withValues(alpha: 0.08);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: fg,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color muted;

  const _MetaLine({
    required this.icon,
    required this.label,
    required this.value,
    required this.muted,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 12, color: muted.withValues(alpha: 0.75)),
        const SizedBox(width: 5),
        Text(
          '$label ',
          style: TextStyle(
            fontSize: 11,
            color: muted.withValues(alpha: 0.7),
            fontWeight: FontWeight.w500,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: muted,
              fontFamily: 'SF Mono',
              fontFamilyFallback: const [
                'Menlo',
                'Monaco',
                'Consolas',
                'monospace',
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          mouseCursor: SystemMouseCursors.click,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 18, color: color),
          ),
        ),
      ),
    );
  }
}
