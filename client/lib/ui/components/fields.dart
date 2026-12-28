import 'package:flutter/material.dart';

import 'icons/zora_icon.dart';
import 'palette.dart';

export 'select.dart';

enum ZoraFieldKind { input, search, multiline, embedded }

/// The embedded variant lets the composer share the field border with its toolbar.
class ZoraField extends StatelessWidget {
  const ZoraField({
    super.key,
    this.controller,
    this.focusNode,
    this.hint,
    this.error,
    this.helper,
    this.kind = ZoraFieldKind.input,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.obscureText = false,
    this.enabled = true,
    this.mono = false,
    this.contextMenuBuilder,
    this.textInputAction,
    this.initialValue,
  }) : assert(controller == null || initialValue == null);
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint, error, helper, initialValue;
  final ZoraFieldKind kind;
  final ValueChanged<String>? onChanged, onSubmitted;
  final bool autofocus, obscureText, enabled, mono;
  final EditableTextContextMenuBuilder? contextMenuBuilder;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    final embedded = kind == ZoraFieldKind.embedded;
    final search = kind == ZoraFieldKind.search;
    final multiline = embedded || kind == ZoraFieldKind.multiline;
    final style = (search ? ZoraPalette.label : const TextStyle()).copyWith(
      fontSize: search ? 12 : 13,
      fontWeight: search ? FontWeight.w400 : null,
      height: multiline ? 22 / 13 : 1.5,
      color: enabled ? c.foreground : c.mutedForeground,
      fontFamily: mono ? 'JetBrains Mono' : null,
      fontFamilyFallback: mono ? const ['SF Mono', 'Menlo', 'monospace'] : null,
    );
    final decoration = embedded
        ? InputDecoration(
            visualDensity: VisualDensity.standard,
            hintText: hint,
            hintMaxLines: 2,
            hintStyle: style.copyWith(color: c.mutedForeground),
            border: InputBorder.none,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 2,
            ),
          )
        : zoraInputDecoration(
            context,
            kind: kind,
            hint: hint,
            helper: helper,
            error: error,
            enabled: enabled,
          );
    return Opacity(
      opacity: enabled ? 1 : .6,
      child: initialValue != null
          ? TextFormField(
              initialValue: initialValue,
              style: style,
              enabled: enabled,
              decoration: decoration,
              onChanged: onChanged,
              onFieldSubmitted: onSubmitted,
              focusNode: focusNode,
              autofocus: autofocus,
              obscureText: obscureText,
              textInputAction: textInputAction,
              minLines: multiline ? 2 : 1,
              maxLines: multiline ? 6 : 1,
            )
          : TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              minLines: multiline ? 2 : 1,
              maxLines: multiline ? 6 : 1,
              style: style,
              enabled: enabled,
              decoration: decoration,
              obscureText: obscureText,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: textInputAction,
              contextMenuBuilder:
                  contextMenuBuilder ??
                  (context, state) => AdaptiveTextSelectionToolbar.editableText(
                    editableTextState: state,
                  ),
            ),
    );
  }
}

InputDecoration zoraInputDecoration(
  BuildContext context, {
  ZoraFieldKind kind = ZoraFieldKind.input,
  String? hint,
  String? error,
  String? helper,
  bool enabled = true,
}) {
  final p = ZoraPalette.of(context);
  final c = p.colors;
  final danger = p.tone(ZoraTone.danger);
  final search = kind == ZoraFieldKind.search;
  final outline = search ? p.controlOutline : c.border;
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(
      search
          ? 999
          : kind == ZoraFieldKind.multiline
          ? 16
          : 12,
    ),
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    hintText: hint,
    helperText: helper,
    errorText: error,
    errorMaxLines: 3,
    helperMaxLines: 3,
    filled: true,
    isDense: true,
    visualDensity: VisualDensity.standard,
    fillColor: WidgetStateColor.resolveWith(
      (s) => !enabled
          ? p.container.withValues(alpha: .6)
          : error != null
          ? danger.fill.withValues(alpha: .25)
          : s.contains(WidgetState.focused)
          ? c.card
          : p.low,
    ),
    prefixIcon: search
        ? Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 6),
            child: ZoraIcon(
              ZoraIcons.search,
              size: 14,
              strokeWidth: 1.9,
              color: c.mutedForeground,
            ),
          )
        : null,
    prefixIconConstraints: search
        ? const BoxConstraints(minWidth: 32, minHeight: 38)
        : null,
    contentPadding: EdgeInsets.symmetric(
      horizontal: 12,
      vertical: search ? 6 : 8,
    ),
    hintStyle: (search ? ZoraPalette.label : const TextStyle()).copyWith(
      color: c.mutedForeground,
      fontSize: search ? 12 : 13,
      fontWeight: search ? FontWeight.w400 : null,
    ),
    helperStyle: TextStyle(color: c.mutedForeground, fontSize: 11),
    errorStyle: TextStyle(color: danger.ink, fontSize: 11),
    border: border(outline),
    enabledBorder: border(outline),
    disabledBorder: border(outline.withValues(alpha: .7)),
    focusedBorder: border(c.primary),
    errorBorder: border(danger.ink.withValues(alpha: .6)),
    focusedErrorBorder: border(danger.ink),
  );
}
