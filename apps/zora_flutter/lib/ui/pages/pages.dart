import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../agent_client/agent_client.dart';
import '../../main.dart';

/// 欢迎主页控制台组件 (Welcome Console)
class WelcomeHomeConsole extends StatelessWidget {
  final ValueChanged<String> onSuggestionClick;

  const WelcomeHomeConsole({super.key, required this.onSuggestionClick});

  @override
  Widget build(BuildContext context) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final primaryColor = isDark
        ? const Color(0xFF818CF8)
        : const Color(0xFF4F46E5);
    final headingColor = isDark ? Colors.white : const Color(0xFF18181B);
    final subtitleColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF52525B);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Sparkles container with subtle pulse/shadow effect
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: primaryColor.withOpacity(0.2)),
              ),
              child: Icon(
                Icons.auto_awesome_outlined,
                color: primaryColor,
                size: 28,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              '要在 Zora Node 中构建或运行什么？',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: headingColor,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Text(
                '向 Zora 本地智能体询问任何事。输入以执行清理、加载本地 LLM 容器、或者编排本地事件。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: subtitleColor,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 36),

            // Quick suggestion action cards
            Container(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                children: [
                  _buildSuggestionCard(
                    title: '🧹 磁盘清理建议',
                    prompt: '帮我检查本地 CPU 负载并做一次垃圾清理',
                    color: Colors.amber,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 12),
                  _buildSuggestionCard(
                    title: '🤖 连接本地 AI 模型',
                    prompt: '启动本地 Ollama 终端并挂载 Llama 模型',
                    color: const Color(0xFF10B981),
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionCard({
    required String title,
    required String prompt,
    required Color color,
    required bool isDark,
  }) {
    final cardBg = isDark
        ? const Color(0xFF18181B).withOpacity(0.5)
        : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF27272A)
        : const Color(0xFFE4E4E7);
    final titleTextColor = color;
    final bodyTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF52525B);

    return InkWell(
      onTap: () => onSuggestionClick(prompt),
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cardBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.2 : 0.02),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: titleTextColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    prompt,
                    style: TextStyle(fontSize: 11, color: bodyTextColor),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: isDark ? const Color(0xFF52525B) : const Color(0xFFA1A1AA),
            ),
          ],
        ),
      ),
    );
  }
}

/// 系统设置页控制台组件 (Settings Workspace accordion tabs)
class SettingsWorkspace extends StatefulWidget {
  final VoidCallback onClose;

  const SettingsWorkspace({super.key, required this.onClose});

  @override
  State<SettingsWorkspace> createState() => _SettingsWorkspaceState();
}

class _SettingsWorkspaceState extends State<SettingsWorkspace> {
  String _activeTab = 'general'; // 'general', 'devices', 'models'
  List<dynamic> _models = [];
  bool _isLoadingModels = true;
  StreamSubscription<ZoraEvent>? _modelEventSub;

  final _hostnameController = TextEditingController(
    text: 'Zora-Redesign-Macbook',
  );
  final _portController = TextEditingController(text: '8080');

  String? _selectedProvider;
  final _nameController = TextEditingController();
  final _endpointController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelIdController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _modelEventSub = AgentClient().events.listen((event) {
      if (event.type == 'model.list_response') {
        if (mounted) {
          setState(() {
            _models = event.payload['models'] as List<dynamic>;
            _isLoadingModels = false;
          });
        }
      }
    });

    AgentClient().fetchModels();
  }

  @override
  void dispose() {
    _modelEventSub?.cancel();
    _hostnameController.dispose();
    _portController.dispose();
    _nameController.dispose();
    _endpointController.dispose();
    _apiKeyController.dispose();
    _modelIdController.dispose();
    super.dispose();
  }

  void _submitModel() {
    final name = _selectedProvider == 'Custom'
        ? _nameController.text.trim()
        : (_selectedProvider ?? 'Custom');
    final endpoint = _endpointController.text.trim();
    final apiKey = _apiKeyController.text.trim();
    final modelId = _modelIdController.text.trim();

    if (name.isEmpty || endpoint.isEmpty || apiKey.isEmpty || modelId.isEmpty) {
      ShadToaster.of(
        context,
      ).show(const ShadToast(description: Text('请填写所有必要字段。')));
      return;
    }

    setState(() {
      _isLoadingModels = true;
    });

    AgentClient().addModel(name, endpoint, apiKey, modelId);

    _nameController.clear();
    _endpointController.clear();
    _apiKeyController.clear();
    _modelIdController.clear();

    ShadToaster.of(
      context,
    ).show(ShadToast(description: Text('正在添加并激活云端模型 "$name"...')));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final sidebarBg = isDark
        ? const Color(0xFF121214).withOpacity(0.6)
        : const Color(0xFFF4F4F5);
    final contentBg = isDark ? const Color(0xFF0F0F11) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF27272A)
        : const Color(0xFFE4E4E7);
    final headerTextColor = isDark ? Colors.white : const Color(0xFF18181B);
    final mutedTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);

    return Row(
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
              const Spacer(),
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
          ),
        ),

        // Right settings content page
        Expanded(
          child: Container(
            color: contentBg,
            padding: const EdgeInsets.all(32),
            alignment: Alignment.topLeft,
            child: SingleChildScrollView(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 600),
                child: _buildRightContentPane(
                  headerTextColor,
                  mutedTextColor,
                  borderColor,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTabButton(String tab, String label) {
    final isSelected = _activeTab == tab;
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final selectedBg = isDark ? const Color(0xFF27272A) : Colors.white;
    final activeTextColor = isDark ? Colors.white : const Color(0xFF18181B);
    final inactiveTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _activeTab = tab;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? selectedBg : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected && !isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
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

  Widget _buildRightContentPane(
    Color headerTextColor,
    Color mutedTextColor,
    Color borderColor,
  ) {
    switch (_activeTab) {
      case 'general':
        return _buildGeneralSettings(headerTextColor, mutedTextColor);
      case 'devices':
        return _buildDevicesSettings(
          headerTextColor,
          mutedTextColor,
          borderColor,
        );
      case 'models':
        return _buildModelsSettings(
          headerTextColor,
          mutedTextColor,
          borderColor,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildGeneralSettings(Color headerTextColor, Color mutedTextColor) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;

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
                color: isDark ? const Color(0xFF1E1E22) : const Color(0xFFF4F4F5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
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
                          final path = result.files.single.path!;
                          final provider = FileImage(File(path));
                          
                          // 提取亮暗模式的配色方案
                          final lightScheme = await ColorScheme.fromImageProvider(
                            provider: provider,
                            brightness: Brightness.light,
                          );
                          final darkScheme = await ColorScheme.fromImageProvider(
                            provider: provider,
                            brightness: Brightness.dark,
                          );
                          
                          userLightSchemeNotifier.value = lightScheme;
                          userDarkSchemeNotifier.value = darkScheme;
                          userSelectedImagePathNotifier.value = path;
                        }
                      } catch (e) {
                        ShadToaster.of(context).show(
                          ShadToast(
                            description: Text('提取颜色失败: $e'),
                          ),
                        );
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

  Widget _buildDevicesSettings(
    Color headerTextColor,
    Color mutedTextColor,
    Color borderColor,
  ) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final cardBg = isDark
        ? const Color(0xFF18181B).withOpacity(0.4)
        : const Color(0xFFF9FAFB);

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
                color: isDark
                    ? const Color(0xFF818CF8)
                    : const Color(0xFF4F46E5),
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

  Widget _buildModelsSettings(
    Color headerTextColor,
    Color mutedTextColor,
    Color borderColor,
  ) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final cardBg = isDark
        ? const Color(0xFF18181B).withOpacity(0.4)
        : const Color(0xFFF9FAFB);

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
        _isLoadingModels
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : Column(
                children: _models.map((model) {
                  final isActive = model['isActive'] == 1;
                  final isMock = model['type'] == 'mock';
                  final highlightBorder = isActive
                      ? (isDark
                            ? const Color(0xFF818CF8).withOpacity(0.6)
                            : const Color(0xFF4F46E5).withOpacity(0.6))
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
                              ? (isDark
                                    ? const Color(0xFF818CF8)
                                    : const Color(0xFF4F46E5))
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
                                    AgentClient().activateModel(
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
                                  AgentClient().deleteModel(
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
          child: ShadSelect<String>(
            placeholder: const Text('选择服务商'),
            options: const [
              ShadOption(value: 'DeepSeek', child: Text('DeepSeek')),
              ShadOption(value: 'OpenAI', child: Text('OpenAI')),
              ShadOption(value: 'Anthropic', child: Text('Anthropic')),
              ShadOption(value: 'LM Studio', child: Text('LM Studio')),
              ShadOption(value: 'Ollama', child: Text('Ollama')),
              ShadOption(
                value: 'Custom',
                child: Text('Custom (OpenAI Compatible)'),
              ),
            ],
            selectedOptionBuilder: (context, value) => Text(value),
            onChanged: (value) {
              setState(() {
                _selectedProvider = value;
                if (value != 'Custom') {
                  _nameController.text = value ?? '';
                  if (value == 'DeepSeek') {
                    _endpointController.text = 'https://api.deepseek.com/v1';
                    _modelIdController.text = 'deepseek-chat';
                  } else if (value == 'OpenAI') {
                    _endpointController.text = 'https://api.openai.com/v1';
                    _modelIdController.text = 'gpt-4o';
                  } else if (value == 'Anthropic') {
                    _endpointController.text = 'https://api.anthropic.com/v1';
                    _modelIdController.text = 'claude-3-5-sonnet-20240620';
                  } else if (value == 'LM Studio') {
                    _endpointController.text = 'http://localhost:1234/v1';
                    _modelIdController.text = 'meta-llama-3-8b-instruct';
                  } else if (value == 'Ollama') {
                    _endpointController.text = 'http://localhost:11434/v1';
                    _modelIdController.text = 'llama3';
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

/// 技能管理中心页面组件 (Skills Workspace)
class SkillsWorkspace extends StatefulWidget {
  final VoidCallback onClose;

  const SkillsWorkspace({super.key, required this.onClose});

  @override
  State<SkillsWorkspace> createState() => _SkillsWorkspaceState();
}

class _SkillsWorkspaceState extends State<SkillsWorkspace> {
  List<dynamic> _skills = [];
  bool _isLoading = true;
  String? _selectedSkillId;
  StreamSubscription<ZoraEvent>? _skillsEventSub;

  @override
  void initState() {
    super.initState();
    _skillsEventSub = AgentClient().events.listen((event) {
      if (event.type == 'skill.list_response') {
        if (mounted) {
          setState(() {
            _skills = event.payload['skills'] as List<dynamic>;
            _isLoading = false;
            // Auto select first skill if none selected
            if (_selectedSkillId == null && _skills.isNotEmpty) {
              _selectedSkillId = _skills.first['id'] as String;
            }
          });
        }
      }
    });

    AgentClient().fetchSkills();
  }

  @override
  void dispose() {
    _skillsEventSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final sidebarBg = isDark
        ? const Color(0xFF121214).withOpacity(0.6)
        : const Color(0xFFF4F4F5);
    final contentBg = isDark ? const Color(0xFF0F0F11) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF27272A)
        : const Color(0xFFE4E4E7);
    final headerTextColor = isDark ? Colors.white : const Color(0xFF18181B);
    final mutedTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);

    return Row(
      children: [
        // Left skill list side panel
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

              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _skills.isEmpty
                    ? Center(
                        child: Text(
                          '暂未扫描到本地技能',
                          style: TextStyle(fontSize: 11, color: mutedTextColor),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _skills.length,
                        itemBuilder: (context, index) {
                          final skill = _skills[index];
                          final skillId = skill['id'] as String;
                          final isSelected = _selectedSkillId == skillId;
                          final isEnabled = skill['enabled'] == true;

                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedSkillId = skillId;
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? (isDark
                                            ? const Color(0xFF27272A)
                                            : Colors.white)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  border: isSelected
                                      ? Border.all(color: borderColor)
                                      : null,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                            style: TextStyle(
                                              fontSize: 9,
                                              color: mutedTextColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: isEnabled
                                            ? Colors.green
                                            : Colors.grey,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),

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
          ),
        ),

        // Right details area
        Expanded(
          child: Container(
            color: contentBg,
            padding: const EdgeInsets.all(32),
            child: _selectedSkillId == null
                ? Center(
                    child: Text(
                      '选择技能查看详细属性',
                      style: TextStyle(fontSize: 13, color: mutedTextColor),
                    ),
                  )
                : _buildDetailPane(
                    _skills.firstWhere((s) => s['id'] == _selectedSkillId),
                    headerTextColor,
                    mutedTextColor,
                    borderColor,
                    isDark,
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailPane(
    dynamic skill,
    Color headerTextColor,
    Color mutedTextColor,
    Color borderColor,
    bool isDark,
  ) {
    final isEnabled = skill['enabled'] == true;
    final triggers =
        (skill['triggers'] as List<dynamic>?)
            ?.map((t) => t.toString())
            .toList() ??
        [];
    final capabilities =
        (skill['capabilities'] as List<dynamic>?)
            ?.map((c) => c.toString())
            .toList() ??
        [];
    final tools =
        (skill['tools'] as List<dynamic>?)?.map((t) => t.toString()).toList() ??
        [];
    final permissions = skill['permissions'] as List<dynamic>? ?? [];
    final instructions = skill['instructions'] as String? ?? '';

    return SingleChildScrollView(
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
                      style: TextStyle(fontSize: 11, color: mutedTextColor),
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
                        AgentClient().toggleSkill(skill['id'] as String, value);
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
              color: isDark ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46),
              height: 1.5,
            ),
          ),

          const Divider(height: 32),

          // Triggers section
          _buildSectionHeader('意图触发词 (Triggers)', headerTextColor),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: triggers
                .map((t) => _buildChip(t, Colors.blue, isDark))
                .toList(),
          ),

          const SizedBox(height: 24),

          // Tools section
          _buildSectionHeader('声明调用工具 (Tools)', headerTextColor),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: tools.isEmpty
                ? [
                    Text(
                      '无工具声明',
                      style: TextStyle(fontSize: 11, color: mutedTextColor),
                    ),
                  ]
                : tools
                      .map((t) => _buildChip(t, Colors.indigo, isDark))
                      .toList(),
          ),

          const SizedBox(height: 24),

          // Permissions section
          _buildSectionHeader('权限声明 (Permissions)', headerTextColor),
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
                  riskColor = Colors.red;
                } else if (risk == 'medium') {
                  riskColor = Colors.amber;
                } else {
                  riskColor = Colors.green;
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF18181B)
                        : const Color(0xFFF9FAFB),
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
                          border: Border.all(color: riskColor.withOpacity(0.2)),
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
          _buildSectionHeader('智能体执行标准 (SOP Instructions)', headerTextColor),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF070708) : const Color(0xFFF4F4F5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              instructions,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: isDark
                    ? const Color(0xFFE4E4E7)
                    : const Color(0xFF27272A),
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color textColor) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: textColor,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildChip(String label, Color baseColor, bool isDark) {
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
