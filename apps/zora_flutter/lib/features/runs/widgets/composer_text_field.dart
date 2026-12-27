import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:flutter/services.dart';

/// Calls the text insertion callback only while the original draft is active.
typedef ComposerPasteHandler = Future<void> Function(
  ValueChanged<String> insert,
);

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
        onPaste((text) {
          if (editor.mounted) {
            _replaceSelection(text, SelectionChangedCause.toolbar);
          }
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
        label: context.l10n.runGenerateImage,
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
    _replaceSelection('\n', SelectionChangedCause.keyboard);
    return KeyEventResult.handled;
  }

  void _replaceSelection(String text, SelectionChangedCause cause) {
    final value = controller.value;
    final context = focusNode.context;
    if (context == null || !value.selection.isValid) return;
    final cursor = TextSelection.collapsed(offset: value.selection.end);
    Actions.invoke(
      context,
      ReplaceTextIntent(
        value.copyWith(selection: cursor),
        text,
        value.selection,
        cause,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: {
        PasteTextIntent: CallbackAction<PasteTextIntent>(
          onInvoke: (_) => onPaste(
            (text) => _replaceSelection(text, SelectionChangedCause.keyboard),
          ),
        ),
      },
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _handleEnter,
        child: ZoraField(
          kind: ZoraFieldKind.embedded,
          controller: controller,
          focusNode: focusNode,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => onSubmit(),
          contextMenuBuilder: _contextMenu,
          hint: context.l10n.runMessageHint,
        ),
      ),
    );
  }
}
