/// Settings → 模型大脑面板（还原 Stitch 模型选择与启用设置）。
///
/// # 结构
/// 1. 顶部 Header（标题 + 副标题 + `+ 接入新模型` 主色胶囊按钮）
/// 2. 用途分段胶囊切换器（对话模型 / 图片生成）
/// 3. 当前默认启用 Spotlight 卡片
/// 4. 备选接入模型分组 Tonal 列表
/// 5. 注册新模型 / 编辑模型配置表单卡片（下拉选择服务商 + 2×2 网格输入 + 样例图校验开关）
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';
import '../settings_view_model.dart';
import 'model_parameter_fields.dart';
import 'settings_surfaces.dart';

typedef _ProviderPreset = ({String provider, String endpoint, String modelId});

class ModelsSettingsPanel extends StatefulWidget {
  final SettingsViewModel viewModel;
  final bool pinnedHeader;
  final bool compact;

  const ModelsSettingsPanel({
    super.key,
    required this.viewModel,
    this.pinnedHeader = false,
    this.compact = false,
  });

  @override
  State<ModelsSettingsPanel> createState() => _ModelsSettingsPanelState();
}

class _ModelsSettingsPanelState extends State<ModelsSettingsPanel> {
  static const Map<String, _ProviderPreset> _providerPresets = {
    'OpenAI': (
      provider: 'openai',
      endpoint: 'https://api.openai.com/v1',
      modelId: 'gpt-4o',
    ),
    'DeepSeek': (
      provider: 'deepseek',
      endpoint: 'https://api.deepseek.com/v1',
      modelId: 'deepseek-flash',
    ),
    'Gemini': (
      provider: 'gemini',
      endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai',
      modelId: 'gemini-2.5-flash',
    ),
    'Anthropic': (
      provider: 'anthropic',
      endpoint: 'https://api.anthropic.com',
      modelId: 'claude-3-5-sonnet-20240620',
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

  static const Map<String, _ProviderPreset> _imageProviderPresets = {
    'OpenAI Image': (
      provider: 'openai',
      endpoint: 'https://api.openai.com/v1',
      modelId: 'gpt-image-1',
    ),
    'Google Gemini (Imagen)': (
      provider: 'gemini',
      endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai',
      modelId: 'gemini-2.5-flash-image',
    ),
    '智谱 CogView': (
      provider: 'zhipu',
      endpoint: 'https://open.bigmodel.cn/api/paas/v4',
      modelId: 'cogview-4',
    ),
    '火山引擎 · 豆包 Seedream': (
      provider: 'volcengine',
      endpoint: 'https://ark.cn-beijing.volces.com/api/v3',
      modelId: 'doubao-seedream-3-0-t2i-250415',
    ),
    '硅基流动 SiliconFlow': (
      provider: 'siliconflow',
      endpoint: 'https://api.siliconflow.cn/v1',
      modelId: 'black-forest-labs/FLUX.1-schnell',
    ),
    'xAI Grok Imagine': (
      provider: 'xai',
      endpoint: 'https://api.x.ai/v1',
      modelId: 'grok-2-image',
    ),
    'Together AI': (
      provider: 'together',
      endpoint: 'https://api.together.xyz/v1',
      modelId: 'black-forest-labs/FLUX.1-schnell',
    ),
    '通义万相 (阿里云百炼)': (
      provider: 'qwen',
      endpoint: 'https://dashscope.aliyuncs.com/api/v1',
      modelId: 'wanx2.1-t2i-turbo',
    ),
    'MiniMax Image': (
      provider: 'minimax',
      endpoint: 'https://api.minimaxi.com/v1',
      modelId: 'image-01',
    ),
    'Mock Local Image': (
      provider: 'mock',
      endpoint: 'local',
      modelId: 'mock-image',
    ),
  };

  static const List<String> _monoFallback = [
    'JetBrains Mono',
    'SF Mono',
    'Menlo',
    'Monaco',
    'Consolas',
    'monospace',
  ];

  final GlobalKey _formSectionKey = GlobalKey();
  final _bodyScrollController = ScrollController();
  final _nameController = TextEditingController();
  final _endpointController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelIdController = TextEditingController();

  String _activePurposeFilter = 'chat';
  String _formPurpose = 'chat';
  String? _selectedProvider;
  String? _editingModelId;
  bool _generateSampleImage = false;
  bool _suppressFormChange = false;
  bool _isScrolled = false;

  Map<String, _ProviderPreset> get _activePresets =>
      _formPurpose == 'image_generation'
          ? _imageProviderPresets
          : _providerPresets;

  List<String> get _providerOptionKeys {
    if (_formPurpose == 'image_generation') {
      return [..._imageProviderPresets.keys, 'Custom'];
    }
    return [
      'OpenAI',
      'DeepSeek',
      'Gemini',
      'Anthropic',
      'Custom',
      '智谱 GLM',
      '通义千问',
      'Kimi',
      'MiniMax',
      'Ollama',
      'LM Studio',
    ];
  }

  @override
  void initState() {
    super.initState();
    _bodyScrollController.addListener(_onBodyScroll);
    _applyPresetFields('OpenAI', purpose: 'chat', invalidate: false);
    for (final c in [
      _nameController,
      _endpointController,
      _apiKeyController,
      _modelIdController,
    ]) {
      c.addListener(_listenerFor(c));
    }
  }

  @override
  void dispose() {
    _bodyScrollController.removeListener(_onBodyScroll);
    _bodyScrollController.dispose();
    for (final c in [
      _nameController,
      _endpointController,
      _apiKeyController,
      _modelIdController,
    ]) {
      c.removeListener(_listenerFor(c));
    }
    _nameController.dispose();
    _endpointController.dispose();
    _apiKeyController.dispose();
    _modelIdController.dispose();
    super.dispose();
  }

  void _onBodyScroll() {
    final scrolled =
        _bodyScrollController.hasClients && _bodyScrollController.offset > 4;
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  VoidCallback _listenerFor(TextEditingController controller) =>
      controller == _apiKeyController || controller == _nameController
      ? _onCredentialsChanged
      : _onFormChanged;

  void _onCredentialsChanged() {
    if (!_suppressFormChange) {
      widget.viewModel.invalidateProbe(keepParameters: true);
    }
  }

  void _onFormChanged() {
    if (_suppressFormChange) return;
    widget.viewModel.invalidateProbe();
  }

  String _providerKeyForUi(String? label) {
    if (label == null) return 'openai_compatible';
    if (label == 'Custom') return 'custom';
    return _imageProviderPresets[label]?.provider ??
        _providerPresets[label]?.provider ??
        'openai_compatible';
  }

  String _optionDisplayLabel(String key) =>
      key == 'Custom' ? 'OpenAI 兼容 (自定义)' : key;

  String? _uiLabelForProvider({
    String? provider,
    String? endpoint,
    String? name,
    String purpose = 'chat',
  }) {
    final presets = purpose == 'image_generation'
        ? _imageProviderPresets
        : _providerPresets;
    final p = (provider ?? '').trim().toLowerCase().replaceAll('-', '_');
    if (p.isEmpty || p == 'custom' || p == 'openai_compatible') {
      final ep = (endpoint ?? '').toLowerCase();
      final n = (name ?? '').toLowerCase();
      for (final e in presets.entries) {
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
    for (final e in presets.entries) {
      if (e.value.provider == p || e.value.provider.toLowerCase() == p) {
        return e.key;
      }
    }
    return 'Custom';
  }

  String _protocolLabel(Map<String, dynamic> model) {
    final isMock = model['type'] == 'mock';
    final isImage = model['purpose']?.toString() == 'image_generation';
    final rawProvider = model['provider']?.toString().trim() ?? '';
    final normalized = rawProvider.toLowerCase().replaceAll('-', '_');
    if (isMock || normalized == 'mock') return '本地沙箱';
    if (isImage && normalized == 'qwen') return '通义万相';
    if (normalized.isEmpty ||
        normalized == 'openai_compatible' ||
        normalized == 'custom') {
      return 'OpenAI 兼容';
    }
    const labels = {
      'openai': 'OpenAI',
      'deepseek': 'DeepSeek',
      'gemini': 'Gemini',
      'anthropic': 'Anthropic',
      'zhipu': '智谱 GLM',
      'qwen': '通义千问',
      'moonshot': 'Kimi',
      'minimax': 'MiniMax',
      'ollama': 'Ollama',
      'siliconflow': '硅基流动',
      'volcengine': '火山引擎',
      'xai': 'xAI',
      'together': 'Together AI',
    };
    return labels[normalized] ?? rawProvider;
  }

  String _displayEndpoint(Map<String, dynamic> model) {
    final isMock =
        model['type'] == 'mock' ||
        model['provider']?.toString().toLowerCase() == 'mock';
    final endpoint = model['endpoint']?.toString() ?? '—';
    if (isMock || endpoint.trim().toLowerCase() == 'local') {
      return 'localhost (离线可用)';
    }
    return endpoint;
  }

  void _applyPresetFields(
    String value, {
    required String purpose,
    bool invalidate = true,
  }) {
    final presets = purpose == 'image_generation'
        ? _imageProviderPresets
        : _providerPresets;
    _suppressFormChange = true;
    try {
      _formPurpose = purpose;
      _selectedProvider = value;
      if (value != 'Custom') {
        final preset = presets[value];
        if (preset != null) {
          if (_editingModelId == null) {
            _nameController.text = value;
            _endpointController.text = preset.endpoint;
            _modelIdController.text = preset.modelId;
          } else if (_nameController.text.trim().isEmpty) {
            _nameController.text = value;
          }
        }
      } else if (_editingModelId == null) {
        _nameController.clear();
        _endpointController.clear();
        _modelIdController.clear();
      }
    } finally {
      _suppressFormChange = false;
    }
    if (invalidate) {
      widget.viewModel.invalidateProbe();
    }
  }

  void _selectPurposeFilter(String purpose) {
    setState(() {
      _activePurposeFilter = purpose;
      if (_editingModelId == null) {
        if (purpose == 'chat') _generateSampleImage = false;
        _apiKeyController.clear();
        _applyPresetFields(
          purpose == 'image_generation' ? 'OpenAI Image' : 'OpenAI',
          purpose: purpose,
          invalidate: false,
        );
      }
    });
    if (_editingModelId == null) {
      widget.viewModel.invalidateProbe();
    }
  }

  void _selectFormPurpose(String purpose) {
    setState(() {
      if (purpose == 'chat') _generateSampleImage = false;
      if (_editingModelId == null) {
        _apiKeyController.clear();
        _applyPresetFields(
          purpose == 'image_generation' ? 'OpenAI Image' : 'OpenAI',
          purpose: purpose,
          invalidate: false,
        );
      } else {
        _formPurpose = purpose;
      }
    });
    widget.viewModel.invalidateProbe();
  }

  void _beginEditModel(Map<String, dynamic> model) {
    final id = model['id']?.toString();
    if (id == null || model['type'] == 'mock') return;
    final purpose = model['purpose']?.toString() ?? 'chat';
    final provider = model['provider']?.toString();
    final endpoint = model['endpoint']?.toString() ?? '';
    final name = model['name']?.toString() ?? '';
    final label = _uiLabelForProvider(
      provider: provider,
      endpoint: endpoint,
      name: name,
      purpose: purpose,
    );
    setState(() {
      _suppressFormChange = true;
      try {
        _editingModelId = id;
        _activePurposeFilter = purpose;
        _formPurpose = purpose;
        _selectedProvider = label;
        _generateSampleImage = false;
        _nameController.text = name;
        _endpointController.text = endpoint;
        _modelIdController.text =
            (model['modelId'] ?? model['model_id'])?.toString() ?? '';
        _apiKeyController.clear();
      } finally {
        _suppressFormChange = false;
      }
    });
    widget.viewModel.invalidateProbe(editing: model);
    _scrollToForm();
  }

  void _cancelEdit({String? keepPurpose}) {
    final targetPurpose = keepPurpose ?? _activePurposeFilter;
    setState(() {
      _suppressFormChange = true;
      try {
        _editingModelId = null;
        _generateSampleImage = false;
        _apiKeyController.clear();
        _applyPresetFields(
          targetPurpose == 'image_generation' ? 'OpenAI Image' : 'OpenAI',
          purpose: targetPurpose,
          invalidate: false,
        );
      } finally {
        _suppressFormChange = false;
      }
    });
    widget.viewModel.invalidateProbe();
  }

  void _scrollToForm() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _formSectionKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: 0.1,
        );
      }
    });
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
    final isMockImage =
        _formPurpose == 'image_generation' &&
        (provider == 'mock' ||
            endpoint.toLowerCase() == 'local' ||
            modelId == 'mock-image');

    if (name.isEmpty || endpoint.isEmpty || modelId.isEmpty) {
      AppToast.info(context, '请填写名称、接口地址与模型 ID。');
      return;
    }
    if (provider != 'mock' && !isMockImage && apiKey.isEmpty && editing == null) {
      AppToast.info(context, '请填写 API Key。');
      return;
    }

    widget.viewModel.testModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      provider: provider,
      purpose: _formPurpose,
      generateSample:
          _formPurpose == 'image_generation' && _generateSampleImage,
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
    if (!widget.viewModel.testPassed || widget.viewModel.probeId == null) {
      AppToast.info(
        context,
        editing != null ? '请先点击「测试」并通过后再保存。' : '请先点击「测试」并通过后再添加。',
      );
      return;
    }

    if (editing != null) {
      widget.viewModel.updateModel(
        id: editing,
        name: name,
        endpoint: endpoint,
        apiKey: apiKey,
        modelId: modelId,
        provider: provider,
        purpose: _formPurpose,
      );
      AppToast.loading(context, '正在保存模型 "$name"...');
      _cancelEdit(keepPurpose: _formPurpose);
    } else {
      widget.viewModel.addModel(
        name: name,
        endpoint: endpoint,
        apiKey: apiKey,
        modelId: modelId,
        provider: provider,
        purpose: _formPurpose,
      );
      AppToast.loading(context, '正在添加模型 "$name"...');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = SettingsSurfacePalette.of(context);
    final vm = widget.viewModel;

    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final chatList = vm.chatModels
            .map((m) => Map<String, dynamic>.from(m as Map))
            .toList(growable: false);
        final imageList = vm.imageModels
            .map((m) => Map<String, dynamic>.from(m as Map))
            .toList(growable: false);

        final currentList = _activePurposeFilter == 'image_generation'
            ? imageList
            : chatList;

        Map<String, dynamic>? activeModel;
        final standbyModels = <Map<String, dynamic>>[];
        for (final item in currentList) {
          if (activeModel == null && item['isActive'] == 1) {
            activeModel = item;
          } else {
            standbyModels.add(item);
          }
        }

        final bodyColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPurposeSwitcher(
              palette: palette,
              chatCount: chatList.length,
              imageCount: imageList.length,
            ),
            const SizedBox(height: 22),

            if (vm.isLoadingModels)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.primary,
                    ),
                  ),
                ),
              )
            else ...[
              _buildSpotlightSection(
                palette: palette,
                activeModel: activeModel,
              ),
              const SizedBox(height: 22),
              _buildStandbySection(
                palette: palette,
                standbyModels: standbyModels,
                hasActive: activeModel != null,
              ),
            ],

            const SizedBox(height: 24),
            Divider(
              height: 1,
              color: palette.outline.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 18),

            Container(
              key: _formSectionKey,
              child: _buildFormSection(palette),
            ),
          ],
        );

        if (!widget.pinnedHeader) {
          return Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(palette),
                const SizedBox(height: 16),
                bodyColumn,
              ],
            ),
          );
        }

        final hPad = widget.compact ? 16.0 : 28.0;
        final topPad = widget.compact ? 16.0 : 24.0;
        final bottomPad = widget.compact ? 16.0 : 24.0;

        return Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, 16),
                decoration: BoxDecoration(
                  color: palette.surface,
                  border: Border(
                    bottom: BorderSide(
                      color: palette.outline.withValues(
                        alpha: _isScrolled ? 0.7 : 0.0,
                      ),
                    ),
                  ),
                ),
                child: _buildHeader(palette),
              ),
              Expanded(
                child: RawScrollbar(
                  controller: _bodyScrollController,
                  thumbColor: palette.mutedForeground.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? 0.45
                        : 0.65,
                  ),
                  thickness: 6.0,
                  radius: const Radius.circular(3.0),
                  padding: const EdgeInsets.only(right: 2.0),
                  interactive: true,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(
                      context,
                    ).copyWith(scrollbars: false),
                    child: SingleChildScrollView(
                      controller: _bodyScrollController,
                      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, bottomPad),
                      child: bodyColumn,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(SettingsSurfacePalette palette) {
    final addBtn = _PillPrimaryButton(
      label: '+ 接入新模型',
      palette: palette,
      onPressed: () {
        if (_editingModelId != null) {
          _cancelEdit(keepPurpose: _activePurposeFilter);
        }
        _scrollToForm();
      },
    );

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '智能体规划器模型',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: palette.foreground,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '选择当前默认启用的推理模型，或管理本地与云端服务接入。',
          style: TextStyle(fontSize: 12.5, color: palette.mutedForeground),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 460) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 12),
              addBtn,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 16),
            addBtn,
          ],
        );
      },
    );
  }

  Widget _buildPurposeSwitcher({
    required SettingsSurfacePalette palette,
    required int chatCount,
    required int imageCount,
  }) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.surfaceLow,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.outline.withValues(alpha: 0.85)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PurposeSegmentButton(
            icon: Icons.chat_bubble_outline_rounded,
            label: '对话模型 ($chatCount)',
            selected: _activePurposeFilter == 'chat',
            palette: palette,
            onTap: () => _selectPurposeFilter('chat'),
          ),
          const SizedBox(width: 4),
          _PurposeSegmentButton(
            icon: Icons.image_outlined,
            label: '图片生成 ($imageCount)',
            selected: _activePurposeFilter == 'image_generation',
            palette: palette,
            onTap: () => _selectPurposeFilter('image_generation'),
          ),
        ],
      ),
    );
  }

  Widget _buildSpotlightSection({
    required SettingsSurfacePalette palette,
    required Map<String, dynamic>? activeModel,
  }) {
    final hintText = _activePurposeFilter == 'image_generation'
        ? '文生图任务将优先使用此模型'
        : '所有新对话将优先使用此模型';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '当前默认启用',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: palette.mutedForeground,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                hintText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: palette.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (activeModel != null)
          _ActiveModelSpotlightCard(
            model: activeModel,
            protocol: _protocolLabel(activeModel),
            displayEndpoint: _displayEndpoint(activeModel),
            palette: palette,
            isEditing: _editingModelId == activeModel['id']?.toString(),
            onEdit: () => _beginEditModel(activeModel),
            onDelete: () =>
                widget.viewModel.deleteModel(activeModel['id'] as String),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: palette.surfaceLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: palette.outline.withValues(alpha: 0.85),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: palette.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _activePurposeFilter == 'image_generation'
                        ? Icons.image_outlined
                        : Icons.cloud_off_outlined,
                    size: 19,
                    color: palette.mutedForeground,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    _activePurposeFilter == 'image_generation'
                        ? '暂未配置图片生成模型，可在下方添加 OpenAI Image 或兼容端点。'
                        : '暂未启用默认对话模型，可在备选列表中启用或新增模型。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.mutedForeground,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _PillOutlineButton(
                  label: '去配置',
                  palette: palette,
                  onPressed: _scrollToForm,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStandbySection({
    required SettingsSurfacePalette palette,
    required List<Map<String, dynamic>> standbyModels,
    required bool hasActive,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '备选接入模型 (${standbyModels.length})',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: palette.mutedForeground,
              ),
            ),
            if (standbyModels.isNotEmpty)
              Flexible(
                child: Text(
                  '点击「启用」即可切换为主力模型',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.mutedForeground,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (standbyModels.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: palette.surfaceLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: palette.outline.withValues(alpha: 0.75),
              ),
            ),
            child: Text(
              hasActive
                  ? '暂无其他备选模型，可在下方继续接入新端点。'
                  : '当前列表为空，请在下方注册新模型。',
              style: TextStyle(fontSize: 12, color: palette.mutedForeground),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: palette.surfaceLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: palette.outline.withValues(alpha: 0.85),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Column(
                children: [
                  for (var i = 0; i < standbyModels.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: palette.outline.withValues(alpha: 0.7),
                      ),
                    _StandbyModelRow(
                      model: standbyModels[i],
                      protocol: _protocolLabel(standbyModels[i]),
                      displayEndpoint: _displayEndpoint(standbyModels[i]),
                      palette: palette,
                      isEditing:
                          _editingModelId == standbyModels[i]['id']?.toString(),
                      onActivate: () => widget.viewModel.activateModel(
                        standbyModels[i]['id'] as String,
                      ),
                      onEdit: () => _beginEditModel(standbyModels[i]),
                      onDelete: () => widget.viewModel.deleteModel(
                        standbyModels[i]['id'] as String,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFormSection(SettingsSurfacePalette palette) {
    final isEditing = _editingModelId != null;
    final vm = widget.viewModel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isEditing ? '编辑模型配置' : '注册新模型',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: palette.foreground,
              ),
            ),
            if (isEditing)
              _PillGhostButton(
                label: '取消编辑',
                palette: palette,
                onPressed: () => _cancelEdit(),
              )
            else
              Flexible(
                child: Text(
                  '密钥将加密存储于本机钥匙串',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.mutedForeground,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: palette.surfaceLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.outline.withValues(alpha: 0.85)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Purpose selector in form
              Text(
                '模型用途',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: palette.mutedForeground,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _SelectablePillChip(
                    label: '对话模型 (Chat)',
                    selected: _formPurpose == 'chat',
                    palette: palette,
                    onTap: () => _selectFormPurpose('chat'),
                  ),
                  _SelectablePillChip(
                    label: '图片生成 (Image)',
                    selected: _formPurpose == 'image_generation',
                    palette: palette,
                    onTap: () => _selectFormPurpose('image_generation'),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2x2 form grid matching latest Stitch mockup (node_10718064903922043568)
              LayoutBuilder(
                builder: (context, constraints) {
                  final providerSelect = _ProviderSelectBlock(
                    selectedValue: _selectedProvider,
                    optionKeys: _providerOptionKeys,
                    labelForKey: _optionDisplayLabel,
                    selectKeySeed:
                        'provider_select_${_formPurpose}_${_editingModelId ?? 'new'}_$_selectedProvider',
                    palette: palette,
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _applyPresetFields(
                          value,
                          purpose: _formPurpose,
                          invalidate: false,
                        );
                      });
                      widget.viewModel.invalidateProbe();
                    },
                  );
                  final baseUrlField = _FormFieldBlock(
                    label: '接口地址 (Base URL)',
                    controller: _endpointController,
                    hintText: _activePresets.values.first.endpoint,
                    palette: palette,
                    mono: true,
                  );
                  final modelIdField = _FormFieldBlock(
                    label: '模型标识 (Model ID)',
                    controller: _modelIdController,
                    hintText: _formPurpose == 'image_generation'
                        ? 'gpt-image-1'
                        : 'gpt-4o',
                    palette: palette,
                    mono: true,
                  );
                  final apiKeyField = _FormFieldBlock(
                    label: '访问密钥 (API Key)',
                    controller: _apiKeyController,
                    hintText: isEditing
                        ? '留空保持原密钥'
                        : 'sk-••••••••••••',
                    palette: palette,
                    mono: true,
                    obscureText: true,
                  );

                  if (constraints.maxWidth >= 520) {
                    return Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: providerSelect),
                            const SizedBox(width: 12),
                            Expanded(child: baseUrlField),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: modelIdField),
                            const SizedBox(width: 12),
                            Expanded(child: apiKeyField),
                          ],
                        ),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      providerSelect,
                      const SizedBox(height: 12),
                      baseUrlField,
                      const SizedBox(height: 12),
                      modelIdField,
                      const SizedBox(height: 12),
                      apiKeyField,
                    ],
                  );
                },
              ),

              if (_selectedProvider == 'Custom') ...[
                const SizedBox(height: 12),
                _FormFieldBlock(
                  label: '自定义服务商名称',
                  controller: _nameController,
                  hintText: '例如: My Custom LLM',
                  palette: palette,
                  mono: false,
                ),
              ],

              ModelParameterFields(
                key: ValueKey(_editingModelId ?? 'new'),
                parameters: vm.parameters,
                notice: vm.parameterNotice,
                onChanged: vm.setModelParameter,
              ),

              if (_formPurpose == 'image_generation') ...[
                const SizedBox(height: 12),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(
                        () => _generateSampleImage = !_generateSampleImage,
                      );
                      widget.viewModel.invalidateProbe(keepParameters: true);
                    },
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _generateSampleImage,
                            activeColor: palette.primary,
                            onChanged: (v) {
                              setState(() => _generateSampleImage = v == true);
                              widget.viewModel.invalidateProbe(
                                keepParameters: true,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '测试时生成一张样例图验证（可能产生生图计费，默认仅检查鉴权）',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.mutedForeground,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final statusWidget = vm.testMessage != null
                      ? _TestStatusBanner(
                          message: vm.testMessage!,
                          passed: vm.testPassed,
                          testing: vm.isTesting,
                          palette: palette,
                        )
                      : null;

                  final actionButtons = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PillGhostButton(
                        label: vm.isTesting ? '测试中…' : '测试连通性',
                        palette: palette,
                        onPressed: vm.isTesting ? null : _testModel,
                      ),
                      const SizedBox(width: 8),
                      _PillPrimaryButton(
                        label: isEditing ? '保存修改' : '保存并接入',
                        palette: palette,
                        onPressed: vm.canSaveModel ? _submitModel : null,
                      ),
                    ],
                  );

                  if (constraints.maxWidth < 460) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (statusWidget != null) ...[
                          statusWidget,
                          const SizedBox(height: 10),
                        ],
                        Align(
                          alignment: Alignment.centerRight,
                          child: actionButtons,
                        ),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      if (statusWidget != null)
                        Expanded(child: statusWidget)
                      else
                        const Spacer(),
                      const SizedBox(width: 12),
                      actionButtons,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActiveModelSpotlightCard extends StatelessWidget {
  final Map<String, dynamic> model;
  final String protocol;
  final String displayEndpoint;
  final SettingsSurfacePalette palette;
  final bool isEditing;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ActiveModelSpotlightCard({
    required this.model,
    required this.protocol,
    required this.displayEndpoint,
    required this.palette,
    required this.isEditing,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isMock = model['type'] == 'mock';
    final isImage = model['purpose']?.toString() == 'image_generation';
    final name = model['name']?.toString() ?? '未命名';
    final modelId = (model['modelId'] ?? model['model_id'])?.toString() ?? '—';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: palette.spotlightFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: palette.primary,
          width: isEditing ? 2.0 : 1.8,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              isImage
                  ? Icons.image_outlined
                  : isMock
                  ? Icons.memory_rounded
                  : Icons.cloud_outlined,
              size: 20,
              color: palette.primaryForeground,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: palette.foreground,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '使用中',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: palette.primaryForeground,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        protocol,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: palette.mutedForeground,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '$modelId  ·  $displayEndpoint',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.mutedForeground,
                    fontFamily: 'JetBrains Mono',
                    fontFamilyFallback: _ModelsSettingsPanelState._monoFallback,
                  ),
                ),
              ],
            ),
          ),
          if (!isMock) ...[
            const SizedBox(width: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CircleIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: '编辑配置',
                  size: 36,
                  iconSize: 16,
                  baseFill: palette.surface,
                  hoverFill: palette.surfaceContainer,
                  borderColor: palette.outline,
                  iconColor: palette.foreground,
                  onTap: onEdit,
                ),
                const SizedBox(width: 6),
                _CircleIconButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: '删除',
                  size: 36,
                  iconSize: 16,
                  baseFill: palette.errorContainer.withValues(alpha: 0),
                  hoverFill: palette.errorContainer,
                  iconColor: palette.destructive,
                  onTap: onDelete,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StandbyModelRow extends StatefulWidget {
  final Map<String, dynamic> model;
  final String protocol;
  final String displayEndpoint;
  final SettingsSurfacePalette palette;
  final bool isEditing;
  final VoidCallback onActivate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _StandbyModelRow({
    required this.model,
    required this.protocol,
    required this.displayEndpoint,
    required this.palette,
    required this.isEditing,
    required this.onActivate,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_StandbyModelRow> createState() => _StandbyModelRowState();
}

class _StandbyModelRowState extends State<_StandbyModelRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final model = widget.model;
    final isMock = model['type'] == 'mock';
    final isImage = model['purpose']?.toString() == 'image_generation';
    final name = model['name']?.toString() ?? '未命名';
    final modelId = (model['modelId'] ?? model['model_id'])?.toString() ?? '—';

    final rowBg = widget.isEditing
        ? palette.primary.withValues(alpha: 0.08)
        : _hovered
        ? palette.surfaceContainer.withValues(alpha: 0.55)
        : palette.surfaceContainer.withValues(alpha: 0);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        color: rowBg,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: palette.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isImage
                    ? Icons.image_outlined
                    : isMock
                    ? Icons.memory_rounded
                    : Icons.cloud_outlined,
                size: 18,
                color: palette.foreground,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: palette.foreground,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surfaceVariant,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          widget.protocol,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: palette.mutedForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$modelId  ·  ${widget.displayEndpoint}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: palette.mutedForeground,
                      fontFamily: 'JetBrains Mono',
                      fontFamilyFallback:
                          _ModelsSettingsPanelState._monoFallback,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PillOutlineButton(
                  label: '启用',
                  palette: palette,
                  hoverFill: palette.primaryContainer,
                  onPressed: widget.onActivate,
                ),
                if (!isMock) ...[
                  const SizedBox(width: 6),
                  _CircleIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: '编辑',
                    size: 32,
                    iconSize: 15,
                    baseFill: palette.surfaceVariant.withValues(alpha: 0),
                    hoverFill: palette.surfaceVariant,
                    iconColor: palette.mutedForeground,
                    onTap: widget.onEdit,
                  ),
                  const SizedBox(width: 2),
                  _CircleIconButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: '删除',
                    size: 32,
                    iconSize: 15,
                    baseFill: palette.errorContainer.withValues(alpha: 0),
                    hoverFill: palette.errorContainer,
                    iconColor: palette.destructive,
                    onTap: widget.onDelete,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PurposeSegmentButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final SettingsSurfacePalette palette;
  final VoidCallback onTap;

  const _PurposeSegmentButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  @override
  State<_PurposeSegmentButton> createState() => _PurposeSegmentButtonState();
}

class _PurposeSegmentButtonState extends State<_PurposeSegmentButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.selected
        ? p.primaryContainer
        : _hovered
        ? p.surfaceContainer
        : p.surfaceContainer.withValues(alpha: 0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 14,
                color: widget.selected ? p.primary : p.mutedForeground,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: widget.selected
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: widget.selected ? p.foreground : p.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectablePillChip extends StatefulWidget {
  final String label;
  final bool selected;
  final SettingsSurfacePalette palette;
  final VoidCallback onTap;

  const _SelectablePillChip({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  @override
  State<_SelectablePillChip> createState() => _SelectablePillChipState();
}

class _SelectablePillChipState extends State<_SelectablePillChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.selected
        ? p.primaryContainer
        : _hovered
        ? p.surfaceContainer
        : p.surface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.selected
                  ? p.primary.withValues(alpha: 0.35)
                  : p.outline,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: widget.selected ? FontWeight.w500 : FontWeight.w400,
              color: widget.selected ? p.foreground : p.mutedForeground,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProviderSelectBlock extends StatelessWidget {
  final String? selectedValue;
  final List<String> optionKeys;
  final String Function(String key) labelForKey;
  final ValueChanged<String?> onChanged;
  final String selectKeySeed;
  final SettingsSurfacePalette palette;

  const _ProviderSelectBlock({
    required this.selectedValue,
    required this.optionKeys,
    required this.labelForKey,
    required this.onChanged,
    required this.selectKeySeed,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '模型服务商',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: palette.mutedForeground,
          ),
        ),
        const SizedBox(height: 5),
        MouseRegion(
          key: const Key('provider_select_trigger'),
          cursor: SystemMouseCursors.click,
          child: SizedBox(
            width: double.infinity,
            child: ShadSelect<String>(
              key: ValueKey(selectKeySeed),
              placeholder: Text(
                '选择服务商',
                style: TextStyle(
                  fontSize: 12,
                  color: palette.mutedForeground.withValues(alpha: 0.7),
                ),
              ),
              initialValue: selectedValue,
              minWidth: 200,
              maxHeight: 280,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: ShadDecoration(
                color: palette.surface,
                border: ShadBorder.all(
                  color: palette.outline,
                  width: 1,
                  radius: BorderRadius.circular(12),
                ),
                focusedBorder: ShadBorder.all(
                  color: palette.primary,
                  width: 1.4,
                  radius: BorderRadius.circular(12),
                ),
              ),
              trailing: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: palette.mutedForeground,
              ),
              options: [
                for (final key in optionKeys)
                  ShadOption<String>(
                    value: key,
                    child: Text(
                      labelForKey(key),
                      style: TextStyle(fontSize: 12, color: palette.foreground),
                    ),
                  ),
              ],
              selectedOptionBuilder: (context, value) => Text(
                labelForKey(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: palette.foreground),
              ),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

class _FormFieldBlock extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hintText;
  final SettingsSurfacePalette palette;
  final bool mono;
  final bool obscureText;

  const _FormFieldBlock({
    required this.label,
    required this.controller,
    required this.hintText,
    required this.palette,
    this.mono = true,
    this.obscureText = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: palette.mutedForeground,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          obscureText: obscureText,
          style: TextStyle(
            fontSize: 12,
            color: palette.foreground,
            fontFamily: mono ? 'JetBrains Mono' : null,
            fontFamilyFallback: mono
                ? _ModelsSettingsPanelState._monoFallback
                : null,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(
              fontSize: 12,
              color: palette.mutedForeground.withValues(alpha: 0.6),
              fontFamily: mono ? 'JetBrains Mono' : null,
              fontFamilyFallback: mono
                  ? _ModelsSettingsPanelState._monoFallback
                  : null,
            ),
            filled: true,
            fillColor: palette.surface,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.outline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.primary, width: 1.4),
            ),
          ),
        ),
      ],
    );
  }
}

class _TestStatusBanner extends StatelessWidget {
  final String message;
  final bool passed;
  final bool testing;
  final SettingsSurfacePalette palette;

  const _TestStatusBanner({
    required this.message,
    required this.passed,
    required this.testing,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final Color color;
    final IconData icon;
    if (testing) {
      color = palette.mutedForeground;
      icon = Icons.sync_rounded;
    } else if (passed) {
      color = const Color(0xFF10B981);
      icon = Icons.check_circle_outline_rounded;
    } else {
      color = palette.destructive;
      icon = Icons.error_outline_rounded;
    }

    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: color),
          ),
        ),
      ],
    );
  }
}

class _PillPrimaryButton extends StatefulWidget {
  final String label;
  final SettingsSurfacePalette palette;
  final VoidCallback? onPressed;

  const _PillPrimaryButton({
    required this.label,
    required this.palette,
    required this.onPressed,
  });

  @override
  State<_PillPrimaryButton> createState() => _PillPrimaryButtonState();
}

class _PillPrimaryButtonState extends State<_PillPrimaryButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final enabled = widget.onPressed != null;
    final base = p.primary;
    final bg = !enabled
        ? base.withValues(alpha: 0.45)
        : _pressed
        ? Color.alphaBlend(Colors.black.withValues(alpha: 0.16), base)
        : _hovered
        ? Color.alphaBlend(Colors.black.withValues(alpha: 0.1), base)
        : base;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: enabled
          ? (_) => setState(() {
                _hovered = false;
                _pressed = false;
              })
          : null,
      child: GestureDetector(
        onTap: widget.onPressed,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: enabled
                  ? p.primaryForeground
                  : p.primaryForeground.withValues(alpha: 0.8),
            ),
          ),
        ),
      ),
    );
  }
}

class _PillOutlineButton extends StatefulWidget {
  final String label;
  final SettingsSurfacePalette palette;
  final Color? hoverFill;
  final VoidCallback? onPressed;

  const _PillOutlineButton({
    required this.label,
    required this.palette,
    this.hoverFill,
    required this.onPressed,
  });

  @override
  State<_PillOutlineButton> createState() => _PillOutlineButtonState();
}

class _PillOutlineButtonState extends State<_PillOutlineButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final hoverColor = widget.hoverFill ?? p.surfaceContainer;
    final bg = _hovered ? hoverColor : p.surface;

    return MouseRegion(
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: p.outline),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: p.foreground,
            ),
          ),
        ),
      ),
    );
  }
}

class _PillGhostButton extends StatefulWidget {
  final String label;
  final SettingsSurfacePalette palette;
  final VoidCallback? onPressed;

  const _PillGhostButton({
    required this.label,
    required this.palette,
    required this.onPressed,
  });

  @override
  State<_PillGhostButton> createState() => _PillGhostButtonState();
}

class _PillGhostButtonState extends State<_PillGhostButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final enabled = widget.onPressed != null;
    final bg = enabled && _hovered
        ? p.surfaceContainer
        : p.surfaceContainer.withValues(alpha: 0);

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: enabled ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: enabled
                  ? p.mutedForeground
                  : p.mutedForeground.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final double size;
  final double iconSize;
  final Color baseFill;
  final Color hoverFill;
  final Color? borderColor;
  final Color iconColor;
  final VoidCallback onTap;

  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.iconSize,
    required this.baseFill,
    required this.hoverFill,
    this.borderColor,
    required this.iconColor,
    required this.onTap,
  });

  @override
  State<_CircleIconButton> createState() => _CircleIconButtonState();
}

class _CircleIconButtonState extends State<_CircleIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final core = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _hovered ? widget.hoverFill : widget.baseFill,
          borderRadius: BorderRadius.circular(999),
          border: widget.borderColor != null
              ? Border.all(color: widget.borderColor!)
              : null,
        ),
        child: Icon(
          widget.icon,
          size: widget.iconSize,
          color: widget.iconColor,
        ),
      ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(message: widget.tooltip, child: core),
    );
  }
}
