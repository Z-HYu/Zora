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

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';
import '../../../ui/widgets/zora_icon_button.dart';
import '../media_input.dart';
import '../run_view_model.dart';
import 'composer_attachments.dart';
import 'composer_text_field.dart';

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
  final List<ComposerAttachment> _selectedFiles = [];
  late final AnimationController _sendPulse;
  bool _sending = false;
  bool _pasting = false;
  final _focus = FocusNode();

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
    _focus.dispose();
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

  Future<void> _pickFiles({bool imagesOnly = false}) async {
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: true,
        type: imagesOnly ? FileType.custom : FileType.any,
        allowedExtensions: imagesOnly
            ? const ['jpg', 'jpeg', 'png', 'webp', 'gif']
            : null,
      );
      if (result != null && mounted) await addFiles(result.files);
    } catch (_) {
      if (mounted) AppToast.error(context, '无法选择文件，请检查访问权限');
    }
  }

  Future<void> addFiles(List<PlatformFile> files) async {
    final added = files.map(ComposerAttachment.new).toList();
    setState(() => _selectedFiles.addAll(added));
    await Future.wait(added.map(_prepare));
  }

  Future<void> _paste(VoidCallback pasteText) async {
    if (_pasting) return;
    final runId = widget.viewModel.selectedRunId;
    setState(() => _pasting = true);
    try {
      final files = await MediaInput.paste();
      if (!mounted || runId != widget.viewModel.selectedRunId) return;
      final images = files.where((f) => ComposerAttachment(f).isImage).toList();
      if (images.isEmpty) {
        pasteText();
      } else {
        await addFiles(images);
      }
    } catch (error) {
      if (!mounted || runId != widget.viewModel.selectedRunId) return;
      if (error is MissingPluginException || error is PlatformException) {
        pasteText();
      } else {
        AppToast.error(context, '无法粘贴图片，请重试');
      }
    } finally {
      if (mounted) setState(() => _pasting = false);
    }
  }

  Future<void> _prepare(ComposerAttachment item) async {
    final retrying = item.status == AttachmentStatus.failed;
    final pending = item.prepare();
    if (retrying) setState(() {});
    await pending;
    if (mounted && _selectedFiles.contains(item)) setState(() {});
  }

  bool get _canSend =>
      !_sending &&
      !_pasting &&
      _selectedFiles.every((item) => item.status == AttachmentStatus.ready);

  void _generateImage() {
    final text = _controller.text.trim();
    if (!text.startsWith('生成一张图片') && !text.startsWith('生成图片')) {
      setPrompt('生成一张图片：$text');
    }
    _focus.requestFocus();
  }

  Future<void> _submit() async {
    var prompt = _controller.text.trim();
    if (prompt.isEmpty && _selectedFiles.isEmpty) return;
    if (!_canSend) return;

    if (prompt.isEmpty) {
      final allImages = _selectedFiles.every((f) => f.isImage);
      prompt = allImages ? '请查看我上传的图片。' : '我上传了文件，请帮我处理。';
    }

    final inputList = <Map<String, dynamic>>[
      {'type': 'text', 'text': prompt},
      ..._selectedFiles.map((f) => f.toInput()),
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
    final colors = ShadTheme.of(context).colorScheme;
    final hasFiles = _selectedFiles.isNotEmpty;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 460;
        final showShortcuts = constraints.maxWidth >= 350;
        final horizontal = compact ? 10.0 : 20.0;
        return Container(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            10,
            horizontal,
            compact ? 10 : 16,
          ),
          decoration: BoxDecoration(
            color: colors.card,
            border: Border(
              top: BorderSide(color: colors.border.withValues(alpha: .6)),
            ),
          ),
          child: Container(
            padding: EdgeInsets.all(compact ? 6 : 10),
            decoration: BoxDecoration(
              color: Color.lerp(colors.card, colors.muted, .5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasFiles) ...[
                  ComposerAttachments(
                    items: _selectedFiles,
                    onRemove: (item) =>
                        setState(() => _selectedFiles.remove(item)),
                    onRetry: _prepare,
                  ),
                  const SizedBox(height: 10),
                  Divider(
                    height: 1,
                    color: colors.border.withValues(alpha: .5),
                  ),
                  const SizedBox(height: 8),
                ],
                ComposerTextField(
                  controller: _controller,
                  focusNode: _focus,
                  onSubmit: _submit,
                  onPaste: _paste,
                  onGenerateImage: _generateImage,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    ZoraIconButton(
                      icon: LucideIcons.image,
                      color: colors.foreground,
                      hoverColor: colors.muted,
                      tooltip: '上传图片',
                      onPressed: () => _pickFiles(imagesOnly: true),
                    ),
                    const SizedBox(width: 4),
                    ZoraIconButton(
                      icon: LucideIcons.paperclip,
                      color: colors.foreground,
                      hoverColor: colors.muted,
                      tooltip: '添加附件',
                      onPressed: _pickFiles,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: showShortcuts
                          ? Text(
                              'Enter 发送 · Shift+Enter 换行',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: colors.mutedForeground,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(width: 8),
                    ScaleTransition(
                      scale: TweenSequence<double>([
                        TweenSequenceItem(
                          tween: Tween(begin: 1.0, end: .91),
                          weight: 40,
                        ),
                        TweenSequenceItem(
                          tween: Tween(begin: .91, end: 1.0),
                          weight: 60,
                        ),
                      ]).animate(_sendPulse),
                      child: Tooltip(
                        message: _canSend || _sending
                            ? '发送'
                            : '请等待读取完成，或重试、移除失败的附件',
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: colors.primaryForeground,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 30),
                            visualDensity: VisualDensity.standard,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const StadiumBorder(),
                          ),
                          onPressed: _canSend ? _submit : null,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                '发送',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                _sending
                                    ? LucideIcons.check
                                    : LucideIcons.arrowRight,
                                size: 14,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
