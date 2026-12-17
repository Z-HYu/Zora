/// 底部指令输入区：附件与发送。
///
/// # 本文件包含
/// - 文本输入 + 多文件选择预览
/// - 组装 `input` ContentPart 列表并调用 [RunViewModel.createRun]
/// - [RunComposerState.setPrompt]：欢迎页建议词回填
///
/// # 未来扩展
/// - 支持语音：[VoiceInputWidget] 结果写入 controller
/// - 草稿持久化、@文件 提及：状态放本 State 或抽 ComposerViewModel
/// - 提交策略（隐私模式 allow_cloud）应从 Settings 注入，勿写死在 AgentClient  alone
///
/// 禁止：在此解析 ZoraEvent 或实现审批逻辑。
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/shell_layout.dart';
import '../../../ui/widgets/zora_icon_button.dart';
import '../run_view_model.dart';

/// Bottom prompt bar: attachments + send via [RunViewModel.createRun].
class RunComposer extends StatefulWidget {
  final RunViewModel viewModel;
  final TextEditingController? controller;

  const RunComposer({super.key, required this.viewModel, this.controller});

  @override
  State<RunComposer> createState() => RunComposerState();
}

class RunComposerState extends State<RunComposer>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _controller;
  late final bool _ownsController;
  final List<PlatformFile> _selectedFiles = [];
  late final AnimationController _sendPulse;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _sendPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _sendPulse.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  /// Allows home suggestions to fill the prompt without owning private state.
  void setPrompt(String text) {
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
  }

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: true,
        type: FileType.any,
      );
      if (result != null && mounted) {
        setState(() {
          _selectedFiles.addAll(result.files);
        });
      }
    } catch (e) {
      debugPrint('Error picking files: $e');
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  bool _isImageExt(String? ext) {
    return const {'jpg', 'jpeg', 'png', 'gif', 'webp'}
        .contains(ext?.toLowerCase());
  }

  String _mimeForExtension(String? ext) {
    return switch (ext?.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _submit() async {
    var prompt = _controller.text.trim();
    if (prompt.isEmpty && _selectedFiles.isEmpty) return;
    if (_sending) return;

    if (prompt.isEmpty) {
      final allImages =
          _selectedFiles.every((f) => _isImageExt(f.extension));
      prompt = allImages ? '请查看我上传的图片。' : '我上传了文件，请帮我处理。';
    }

    final inputList = <Map<String, dynamic>>[
      {'type': 'text', 'text': prompt},
      ..._selectedFiles.map((f) {
        final isImage = _isImageExt(f.extension);
        final mime = _mimeForExtension(f.extension);
        return {
          'type': isImage ? 'image' : 'file',
          'uri': f.path ?? '',
          'mime': mime,
          'name': f.name,
          'path': f.path,
          'size': f.size,
        };
      }),
    ];

    setState(() => _sending = true);
    _sendPulse.forward(from: 0);

    widget.viewModel.createRun(
      prompt,
      runId: widget.viewModel.selectedRunId,
      input: inputList,
    );

    setState(() {
      _selectedFiles.clear();
    });
    _controller.clear();

    // Brief send feedback so the user feels the action registered.
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final areaBg = theme.colorScheme.card;
    final borderColor = theme.colorScheme.border;
    final compact = ShellLayout.isCompact(MediaQuery.sizeOf(context).width);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final padH = compact ? 10.0 : 16.0;
    final hasFiles = _selectedFiles.isNotEmpty;

    return Container(
      padding: EdgeInsets.fromLTRB(
        padH,
        compact ? 8.0 : 6.0,
        padH,
        compact ? 10.0 + (keyboard > 0 ? 4.0 : 0.0) : 14.0,
      ),
      color: areaBg,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.muted.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(hasFiles ? 20 : 999),
                    border: Border.all(
                      color: borderColor.withValues(alpha: 0.75),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_selectedFiles.isNotEmpty)
                        Container(
                          height: 64,
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _selectedFiles.length,
                            itemBuilder: (context, index) {
                              final file = _selectedFiles[index];
                              final isImage = [
                                'jpg',
                                'jpeg',
                                'png',
                                'gif',
                                'webp',
                              ].contains(file.extension?.toLowerCase());
                              return Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.muted,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: theme.colorScheme.border,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isImage && file.path != null)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: Image.file(
                                          File(file.path!),
                                          width: 36,
                                          height: 36,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    else
                                      Icon(
                                        Icons.insert_drive_file_outlined,
                                        size: 24,
                                        color:
                                            theme.colorScheme.mutedForeground,
                                      ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          constraints: const BoxConstraints(
                                            maxWidth: 120,
                                          ),
                                          child: Text(
                                            file.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color:
                                                  theme.colorScheme.foreground,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          _formatFileSize(file.size),
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: theme
                                                .colorScheme
                                                .mutedForeground,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _selectedFiles.removeAt(index);
                                        });
                                      },
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: Padding(
                                          padding: const EdgeInsets.all(2),
                                          child: Icon(
                                            Icons.close_rounded,
                                            size: 14,
                                            color: theme
                                                .colorScheme
                                                .mutedForeground,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      Row(
                        children: [
                          ZoraIconButton(
                            icon: Icons.add_circle_outline_rounded,
                            color: theme.colorScheme.mutedForeground,
                            size: 30,
                            iconSize: 19,
                            onPressed: _pickFiles,
                            tooltip: '上传文件与图片',
                          ),
                          const SizedBox(width: 4),
                          ZoraIconButton(
                            icon: Icons.auto_awesome_outlined,
                            color: theme.colorScheme.mutedForeground,
                            size: 30,
                            iconSize: 17,
                            onPressed: () {
                              final cur = _controller.text.trim();
                              if (cur.isEmpty) {
                                setPrompt('生成一张图片：');
                              } else if (!cur.startsWith('生成一张图片') &&
                                  !cur.startsWith('生成图片')) {
                                setPrompt('生成一张图片：$cur');
                              }
                            },
                            tooltip: '生成图片',
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              onSubmitted: (_) => _submit(),
                              decoration: const InputDecoration(
                                hintText: '给 Zora 发送消息…',
                                hintStyle: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ScaleTransition(
                            scale: TweenSequence<double>([
                              TweenSequenceItem(
                                tween: Tween<double>(
                                  begin: 1.0,
                                  end: 0.86,
                                ).chain(CurveTween(curve: Curves.easeOut)),
                                weight: 40,
                              ),
                              TweenSequenceItem(
                                tween: Tween<double>(
                                  begin: 0.86,
                                  end: 1.08,
                                ).chain(CurveTween(curve: Curves.easeOut)),
                                weight: 35,
                              ),
                              TweenSequenceItem(
                                tween: Tween<double>(
                                  begin: 1.08,
                                  end: 1.0,
                                ).chain(CurveTween(curve: Curves.easeOut)),
                                weight: 25,
                              ),
                            ]).animate(_sendPulse),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: _sending
                                    ? theme.colorScheme.primary.withValues(
                                        alpha: 0.75,
                                      )
                                    : theme.colorScheme.primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: _sending ? 12 : 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: IconButton(
                                icon: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 180),
                                  child: Icon(
                                    _sending
                                        ? Icons.check_rounded
                                        : Icons.send_rounded,
                                    key: ValueKey(_sending),
                                    size: 14,
                                    color: theme.colorScheme.primaryForeground,
                                  ),
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: _sending ? null : _submit,
                                splashRadius: 16,
                                tooltip: '发送',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
