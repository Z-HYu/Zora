import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

typedef ComposerPasteHandler = Future<void> Function(VoidCallback pasteText);

/// Keep keyboard and editing menu paste local to the message field.
class ComposerTextField extends StatelessWidget {
  const ComposerTextField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onGenerateImage,
    required this.onSubmit,
    required this.onPaste,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onGenerateImage;
  final VoidCallback onSubmit;
  final ComposerPasteHandler onPaste;

  Widget _contextMenu(BuildContext context, EditableTextState editor) {
    final items = editor.contextMenuButtonItems;
    final index = items.indexWhere(
      (item) => item.type == ContextMenuButtonType.paste,
    );
    final paste = ContextMenuButtonItem(
      type: ContextMenuButtonType.paste,
      onPressed: () {
        editor.hideToolbar();
        onPaste(() {
          if (editor.mounted) editor.pasteText(SelectionChangedCause.toolbar);
        });
      },
    );
    // Flutter omits Paste when the clipboard has an image but no text.
    if (index < 0) {
      items.insert(0, paste);
    } else {
      items[index] = paste;
    }
    items.add(
      ContextMenuButtonItem(
        label: '生成图片',
        onPressed: () {
          editor.hideToolbar();
          onGenerateImage();
        },
      ),
    );
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editor.contextMenuAnchors,
      buttonItems: items,
    );
  }

  KeyEventResult _handleEnter(FocusNode node, KeyEvent event) {
    final value = controller.value;
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.numpadEnter) ||
        keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        !value.composing.isCollapsed ||
        !value.selection.isValid) {
      return KeyEventResult.ignored;
    }
    if (!keyboard.isShiftPressed) {
      onSubmit();
      return KeyEventResult.handled;
    }
    final cursor = TextSelection.collapsed(offset: value.selection.end);
    Actions.invoke(
      focusNode.context!,
      ReplaceTextIntent(
        value.copyWith(selection: cursor),
        '\n',
        value.selection,
        SelectionChangedCause.keyboard,
      ),
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final textStyle = TextStyle(
      fontSize: 13,
      height: 22 / 13,
      color: colors.foreground,
    );
    return Actions(
      actions: {PasteTextIntent: _ComposerPasteAction(onPaste)},
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _handleEnter,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          minLines: 2,
          maxLines: 6,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => onSubmit(),
          contextMenuBuilder: _contextMenu,
          decoration: InputDecoration(
            visualDensity: VisualDensity.standard,
            hintText: '补充说明或继续提问，支持粘贴截图或换行输入多行指令…',
            hintMaxLines: 2,
            hintStyle: textStyle.copyWith(color: colors.mutedForeground),
            border: InputBorder.none,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 2,
            ),
          ),
          style: textStyle,
        ),
      ),
    );
  }
}

class _ComposerPasteAction extends Action<PasteTextIntent> {
  _ComposerPasteAction(this.paste);

  final ComposerPasteHandler paste;

  @override
  Future<void> invoke(PasteTextIntent intent) {
    // Flutter only exposes callingAction during the synchronous invocation.
    final textAction = callingAction;
    return paste(() => textAction?.invoke(intent));
  }
}
