/// 底部指令输入区：附件与发送。
///
/// # 本文件包含
/// - 文本输入 + 多文件选择预览
/// - 组装 `input` ContentPart 列表并调用 [RunActions.createRun]
/// - [RunComposerState.setPrompt]：欢迎页建议词回填
///
/// # 未来扩展
/// - 支持语音：[VoiceInputWidget] 结果写入 controller
/// - 提交策略（隐私模式 allow_cloud）应从 Settings 注入，勿写死在 AgentClient  alone
///
/// 禁止：在此解析 ZoraEvent 或实现审批逻辑。
library;

import 'package:zora_flutter/l10n/l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';
import '../../skills/skill_models.dart';
import '../../skills/skill_picker.dart';
import '../../skills/skill_catalog.dart';
import '../media_input.dart';
import '../run_actions.dart';
import '../state/run_drafts.dart';
import '../state/workspace_models.dart';
import 'composer_add_menu.dart';
import 'composer_attachments.dart';
import 'composer_text_field.dart';

/// Bottom prompt bar: attachments + send via [RunActions.createRun].
class RunComposer extends StatefulWidget {
  final RunActions actions;
  final TextEditingController? controller;
  final bool cancelling;
  final bool changingModel;

  const RunComposer({
    super.key,
    required this.actions,
    this.controller,
    this.cancelling = false,
    this.changingModel = false,
  });

  @override
  State<RunComposer> createState() => RunComposerState();
}

class RunComposerState extends State<RunComposer>
    with SingleTickerProviderStateMixin {
  late TextEditingController _controller;
  final List<ComposerAttachment> _selectedFiles = [];
  late final AnimationController _sendPulse;
  bool _sending = false;
  bool _imageMode = false;
  bool _pasting = false;
  final _focus = FocusNode();
  SkillChoice? _choice;

  late DraftOwner _owner;
  int _revision = 0;
  DraftOwner get _target =>
      (widget.actions.scope, widget.actions.selectedThreadId);

  bool _current(int revision) => revision == _revision && _target == _owner;

  void _claimDraft() {
    if (_owner.$2 == null && _target == _owner) widget.actions.claimDraft();
  }

  void _onEdit() {
    if (_target != _owner) return;
    if (_controller.text.isNotEmpty) _claimDraft();
    widget.actions.drafts.edit(_owner, _controller.value);
  }

  void _attachController() {
    final saved = widget.actions.drafts.read(_owner);
    _controller = widget.controller ?? TextEditingController.fromValue(saved);
    if (widget.controller != null) {
      if (saved.text.isNotEmpty || _controller.text.isEmpty) {
        _controller.value = saved;
      } else {
        // An injected, prefilled controller can seed a new editor. Riverpod
        // writes must wait until this widget finishes mounting.
        final revision = _revision;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _current(revision)) _onEdit();
        });
      }
    }
    _controller.addListener(_onEdit);
    if (_controller.text.isNotEmpty) _claimDraft();
  }

  void _detachController(RunComposer owner) {
    _controller.removeListener(_onEdit);
    if (owner.controller == null) _controller.dispose();
  }

  @override
  void didUpdateWidget(RunComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _target;
    final replaced = oldWidget.controller != widget.controller;
    final switched =
        next != _owner || oldWidget.actions.drafts != widget.actions.drafts;
    if (!switched && !replaced) return;
    _revision++;
    _owner = next;
    if (replaced) {
      _detachController(oldWidget);
      _attachController();
    } else {
      // Restoring the incoming owner is not an edit to either draft.
      _controller.removeListener(_onEdit);
      _controller.value = widget.actions.drafts.read(next);
      _controller.addListener(_onEdit);
    }
    _choice = null;
    _selectedFiles.clear();
    _imageMode = false;
    _sending = false;
    _pasting = false;
  }

  Future<void> _pickSkill() async {
    _claimDraft();
    final revision = _revision;
    final choice = await showDialog<SkillChoice>(
      context: context,
      builder: (_) => const SkillPicker(),
    );
    if (!mounted || !_current(revision) || choice == null) return;
    useSkill(choice);
  }

  void useSkill(SkillChoice choice) {
    if (_target != _owner) return;
    _claimDraft();
    setState(() {
      _choice = choice.id == '' ? null : choice;
      if (_choice != null) _imageMode = false;
    });
    _focus.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    _owner = _target;
    _focus.addListener(_onFocusChanged);
    _attachController();
    _sendPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  void _onFocusChanged() => setState(() {});

  @override
  void dispose() {
    _focus.dispose();
    _sendPulse.dispose();
    _detachController(widget);
    super.dispose();
  }

  /// Allows home suggestions to fill the prompt without owning private state.
  void setPrompt(String text) {
    if (_imageMode) setState(() => _imageMode = false);
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
  }

  Future<void> _pickFiles({bool imagesOnly = false}) async {
    _claimDraft();
    final revision = _revision;
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: true,
        type: imagesOnly ? FileType.custom : FileType.any,
        allowedExtensions: imagesOnly
            ? const ['jpg', 'jpeg', 'png', 'webp', 'gif']
            : null,
      );
      if (mounted && result != null && _current(revision)) {
        await addFiles(result.files);
      }
    } catch (_) {
      if (mounted && _current(revision)) {
        AppToast.error(context, context.l10n.runFilePickerFailed);
      }
    }
  }

  Future<void> addFiles(List<PlatformFile> files) async {
    if (_target != _owner || files.isEmpty) return;
    _claimDraft();
    final added = files.map(ComposerAttachment.new).toList();
    setState(() => _selectedFiles.addAll(added));
    await Future.wait(added.map(_prepare));
  }

  Future<List<PlatformFile>> _clipboardFiles() async {
    try {
      return await MediaInput.paste();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<void> _paste(ValueChanged<String> insert) async {
    if (_pasting || _target != _owner) return;
    _claimDraft();
    final revision = _revision;
    setState(() => _pasting = true);
    try {
      final files = await _clipboardFiles();
      if (!mounted || !_current(revision)) return;
      final images = files.where((f) => ComposerAttachment(f).isImage).toList();
      if (images.isNotEmpty) {
        await addFiles(images);
        return;
      }
      // Check ownership after the asynchronous clipboard read, before editing
      // the controller. A native paste action would do this read internally.
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || !_current(revision)) return;
      if (data?.text case final text?) insert(text);
    } catch (_) {
      if (mounted && _current(revision)) {
        AppToast.error(context, context.l10n.runPasteFailed);
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _pasting = false);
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
      widget.actions.canSend &&
      !_sending &&
      !_pasting &&
      _selectedFiles.every((item) => item.status == AttachmentStatus.ready);

  void _generateImage() {
    _claimDraft();
    setState(() {
      _choice = null;
      _imageMode = true;
    });
    _focus.requestFocus();
  }

  Future<void> _submit() async {
    if (!_canSend || _target != _owner) return;
    final revision = _revision;
    final original = _controller.text;
    final attachments = List.of(_selectedFiles);
    if (_imageMode &&
        attachments.any((item) => !item.isImage || item.mime == 'image/gif')) {
      AppToast.error(context, context.l10n.runReferenceFormats);
      return;
    }
    if (_imageMode &&
        (attachments.length > 4 ||
            attachments.any((item) => item.file.size > 10 * 1024 * 1024))) {
      AppToast.error(context, context.l10n.runReferenceLimits);
      return;
    }
    if (_imageMode && original.trim().isEmpty) {
      AppToast.info(context, context.l10n.runImagePromptRequired);
      return;
    }
    var prompt = _imageMode ? original : original.trim();
    if (prompt.isEmpty && _selectedFiles.isEmpty) return;
    if (prompt.isEmpty) {
      final allImages = _selectedFiles.every((f) => f.isImage);
      prompt = allImages
          ? context.l10n.runViewUploads
          : context.l10n.runProcessUploads;
    }

    final inputList = <Map<String, dynamic>>[
      {
        'type': 'text',
        'text': prompt,
        if (_imageMode) 'intent': 'image.generate',
      },
      ..._selectedFiles.map((f) => f.toInput()),
    ];

    setState(() => _sending = true);
    _sendPulse.forward(from: 0);

    final choice = _choice;
    final threadId = widget.actions.selectedThreadId;
    if (choice == null) {
      widget.actions.createRun(prompt, threadId: threadId, input: inputList);
    } else {
      if (choice.id != null) {
        final skills = ProviderScope.containerOf(
          context,
          listen: false,
        ).read(skillCatalogProvider.notifier);
        final available = await skills.available(choice.id!);
        if (!mounted || !_current(revision)) return;
        if (!available ||
            !widget.actions.canSend ||
            choice != _choice ||
            original != _controller.text ||
            !listEquals(attachments, _selectedFiles)) {
          setState(() => _sending = false);
          AppToast.error(context, context.l10n.runSkillChanged);
          return;
        }
      }
      widget.actions.createSkillRun(
        prompt,
        threadId: threadId,
        input: inputList,
        skillSelection: choice.payload,
      );
    }

    setState(() {
      _choice = null;
      _imageMode = false;
      _selectedFiles.clear();
    });
    if (original.isNotEmpty) widget.actions.drafts.submitted(_owner);
    _controller.clear();

    // Brief send feedback so the user feels the action registered.
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (mounted && revision == _revision) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final hasFiles = _selectedFiles.isNotEmpty;
    final active = widget.actions.confirmedActiveRunId;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 460;
        final models = {
          for (final model in widget.actions.models.map(ModelConfig.new))
            if (model.id case final String id) id: model,
        };
        final stackTools = models.isNotEmpty && constraints.maxWidth < 350;
        final showShortcuts =
            constraints.maxWidth >= (models.isEmpty ? 350 : 600);
        final modelPicker = SizedBox(
          width: 214,
          child: _ComposerModelPicker(
            actions: widget.actions,
            models: models,
            changingModel: widget.changingModel,
          ),
        );
        final tools = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ComposerAddMenu(
              onUploadImage: () => _pickFiles(imagesOnly: true),
              onAttachFile: _pickFiles,
              imageMode: _imageMode,
              onToggleImageMode: _sending
                  ? null
                  : _imageMode
                  ? () => setState(() => _imageMode = false)
                  : _generateImage,
            ),
            if (widget.actions.supportsSkillSelection)
              ZoraIconButton(
                icon: Icons.extension_outlined,
                tooltip: context.l10n.runSelectSkill,
                onPressed: _sending ? null : _pickSkill,
                isActive: _choice != null,
                color: colors.foreground,
                hoverColor: colors.muted,
              ),
          ],
        );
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
              color: ZoraPalette.of(context).low,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _focus.hasFocus ? colors.primary : colors.border,
              ),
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
                if (_imageMode)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ZoraRemovableChip(
                      label: context.l10n.runDirectImage,
                      onDeleted: () => setState(() => _imageMode = false),
                    ),
                  ),
                if (_choice != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ZoraRemovableChip(
                      label: _choice!.name,
                      onDeleted: () => setState(() => _choice = null),
                    ),
                  ),
                ComposerTextField(
                  // The editor owns undo history independently of controller text.
                  key: ValueKey(_owner),
                  controller: _controller,
                  focusNode: _focus,
                  onSubmit: _submit,
                  onPaste: _paste,
                  onGenerateImage: _generateImage,
                ),
                const SizedBox(height: 12),
                if (stackTools) ...[
                  Align(alignment: Alignment.centerLeft, child: tools),
                  const SizedBox(height: 6),
                ],
                Row(
                  children: [
                    if (!stackTools) ...[tools, const SizedBox(width: 6)],
                    if (showShortcuts)
                      Expanded(
                        child: Text(
                          context.l10n.runSendShortcut,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    if (!showShortcuts)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: models.isEmpty ? null : modelPicker,
                        ),
                      )
                    else if (models.isNotEmpty)
                      modelPicker,
                    const SizedBox(width: 8),
                    if (active != null)
                      ZoraButton(
                        onPressed: widget.cancelling
                            ? null
                            : () => widget.actions.cancelRun(active),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(context.l10n.runStop),
                            SizedBox(width: 6),
                            Icon(Icons.stop_rounded, size: 14),
                          ],
                        ),
                      )
                    else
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
                          message: !widget.actions.canSend
                              ? context.l10n.runChatNotReady
                              : _canSend || _sending
                              ? context.l10n.runSend
                              : context.l10n.runWaitForUploads,
                          child: ZoraButton(
                            onPressed: _canSend ? _submit : null,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(context.l10n.runSend),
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

class _ComposerModelPicker extends StatelessWidget {
  const _ComposerModelPicker({
    required this.actions,
    required this.models,
    required this.changingModel,
  });

  final bool changingModel;

  final RunActions actions;
  final Map<String, ModelConfig> models;

  @override
  Widget build(BuildContext context) {
    String label(String id) =>
        models[id]?.label ?? context.l10n.runUnnamedModel;
    final current = actions.composerModelId;
    final target = (actions.scope, actions.selectedThreadId);
    return Tooltip(
      message: current != null && models.containsKey(current)
          ? context.l10n.runSwitchToModel(label(current))
          : context.l10n.runSwitchModel,
      child: ZoraSelect<String>(
        key: ValueKey(target),
        small: true,
        options: models.keys.toList(),
        value: models.containsKey(current) ? current : null,
        placeholder: context.l10n.runSelectModel,
        label: label,
        tag: (id) =>
            models[id]?.isActive == true ? context.l10n.runDefault : null,
        onChanged: changingModel
            ? null
            : (id) {
                if (target == (actions.scope, actions.selectedThreadId) &&
                    id != null &&
                    id != current) {
                  actions.selectComposerModel(id);
                }
              },
      ),
    );
  }
}
