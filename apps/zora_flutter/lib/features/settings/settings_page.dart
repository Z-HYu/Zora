import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../main.dart';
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
  final _nameController = TextEditingController();
  final _endpointController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelIdController = TextEditingController();

  static const Map<String, ({String endpoint, String modelId})> _providerPresets = {
    'Gemini': (
      endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai',
      modelId: 'gemini-2.5-flash',
    ),
    'DeepSeek': (
      endpoint: 'https://api.deepseek.com/v1',
      modelId: 'deepseek-chat',
    ),
    'OpenAI': (
      endpoint: 'https://api.openai.com/v1',
      modelId: 'gpt-4o',
    ),
    'Anthropic': (
      endpoint: 'https://api.anthropic.com/v1',
      modelId: 'claude-3-5-sonnet-20240620',
    ),
    'LM Studio': (
      endpoint: 'http://localhost:1234/v1',
      modelId: 'meta-llama-3-8b-instruct',
    ),
    'Ollama': (
      endpoint: 'http://localhost:11434/v1',
      modelId: 'llama3',
    ),
  };

  @override
  void initState() {
    super.initState();
    _viewModel = widget.viewModel ?? SettingsViewModel();
    _viewModel.addListener(_onViewModelChanged);
  }

  @override
  void dispose() {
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

  void _submitModel() {
    final name = _selectedProvider == 'Custom'
        ? _nameController.text.trim()
        : (_selectedProvider ?? 'Custom');
    final endpoint = _endpointController.text.trim();
    final apiKey = _apiKeyController.text.trim();
    final modelId = _modelIdController.text.trim();

    if (name.isEmpty || endpoint.isEmpty || apiKey.isEmpty || modelId.isEmpty) {
      ShadToaster.of(context).show(
        const ShadToast(description: Text('请填写所有必要字段。')),
      );
      return;
    }

    _viewModel.addModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
    );

    _nameController.clear();
    _endpointController.clear();
    _apiKeyController.clear();
    _modelIdController.clear();

    ShadToaster.of(context).show(
      ShadToast(description: Text('正在添加并激活云端模型 "$name"...')),
    );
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
                        userLightSchemeNotifier.value = null;
                        userDarkSchemeNotifier.value = null;
                        userSelectedImagePathNotifier.value = null;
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
                        if (result != null && result.files.single.path != null) {
                          userSelectedImagePathNotifier.value = result.files.single.path;
                        }
                      } catch (e) {
                        if (kDebugMode) {
                          print('Error picking wallpaper: $e');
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

        // Active model display list
        _viewModel.isLoadingModels
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : Column(
                children: _viewModel.models.map((model) {
                  final isActive = model['isActive'] == 1;
                  final isMock = model['type'] == 'mock';
                  final highlightBorder = isActive
                      ? theme.colorScheme.primary.withOpacity(0.6)
                      : borderColor;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: highlightBorder,
                        width: isActive ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          isMock ? Icons.laptop_windows : Icons.cloud_queue,
                          color: isActive
                              ? theme.colorScheme.primary
                              : mutedTextColor,
                          size: 24,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    model['name'] as String,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: headerTextColor,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isActive
                                          ? Colors.green.withOpacity(0.1)
                                          : mutedTextColor.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      isActive ? '当前开启' : '未开启',
                                      style: TextStyle(
                                        color: isActive
                                            ? Colors.green
                                            : mutedTextColor,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Endpoint: ${model['endpoint']}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                ),
                              ),
                              Text(
                                'Model ID: ${model['modelId']}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          children: [
                            if (!isActive)
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: ShadButton.outline(
                                  size: ShadButtonSize.sm,
                                  onPressed: () {
                                    _viewModel.activateModel(
                                      model['id'] as String,
                                    );
                                  },
                                  child: const Text('启用'),
                                ),
                              ),
                            if (!isMock) ...[
                              const SizedBox(height: 4),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                  size: 18,
                                ),
                                onPressed: () {
                                  _viewModel.deleteModel(
                                    model['id'] as String,
                                  );
                                },
                                mouseCursor: SystemMouseCursors.click,
                                tooltip: '删除配置',
                                splashRadius: 16,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),

        const Divider(height: 48),

        // Cloud Endpoint form
        Text(
          '注册新云端模型',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: headerTextColor,
          ),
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
              placeholder: const Text('选择服务商'),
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
                  if (value != null && value != 'Custom') {
                    _nameController.text = value;
                    final preset = _providerPresets[value];
                    if (preset != null) {
                      _endpointController.text = preset.endpoint;
                      _modelIdController.text = preset.modelId;
                    }
                  } else {
                    _nameController.clear();
                    _endpointController.clear();
                    _modelIdController.clear();
                  }
                });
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
          placeholder: const Text('sk-...'),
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
        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: ShadButton(
              onPressed: _submitModel,
              child: const Text('注册并激活模型'),
            ),
          ),
        ),
      ],
    );
  }
}
