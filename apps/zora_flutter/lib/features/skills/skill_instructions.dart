import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:zora_flutter/ui/components/components.dart';

class SkillInstructions extends StatefulWidget {
  const SkillInstructions({
    super.key,
    required this.instructions,
    required this.panel,
  });

  final String instructions;
  final BoxDecoration panel;

  @override
  State<SkillInstructions> createState() => _SkillInstructionsState();
}

class _SkillInstructionsState extends State<SkillInstructions> {
  Timer? _reset;
  bool? _copied;

  Future<void> _copy() async {
    final source = widget.instructions;
    bool copied;
    try {
      await Clipboard.setData(ClipboardData(text: source));
      copied = true;
    } on PlatformException {
      copied = false;
    }
    if (!mounted || source != widget.instructions) return;
    setState(() => _copied = copied);
    _reset?.cancel();
    _reset = Timer(
      const Duration(milliseconds: 1200),
      () => setState(() => _copied = null),
    );
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.skillDetailsLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ZoraButton(
              variant: ZoraButtonVariant.outline,
              small: true,
              onPressed: widget.instructions.isEmpty ? null : _copy,

              icon: Icon(
                _copied == true ? LucideIcons.check : LucideIcons.copy,
                size: 12,
              ),
              child: Text(switch (_copied) {
                true => context.l10n.skillCopied,
                false => context.l10n.skillCopyError,
                null => context.l10n.skillCopyInstructions,
              }),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: widget.panel,
          child: _InstructionText(widget.instructions),
        ),
      ],
    );
  }
}

// Render the simple heading/list format locally. Imported text must never
// fetch embedded images, open links or execute HTML when inspected.
class _InstructionText extends StatelessWidget {
  const _InstructionText(this.source);
  final String source;
  static final _marker = RegExp(r'^(\d{1,6}\.|[-*])\s+');
  static final _bold = RegExp(r'\*\*([^*]+)\*\*');

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: 12.5,
      height: 1.625,
      color: colors.foreground,
    );
    final lines = source.trim().split(RegExp(r'\r?\n'));
    if (lines.length > 120 ||
        source.contains('```') ||
        !lines.any((s) => s.startsWith('# ') || _marker.hasMatch(s))) {
      return SelectableText(source, style: style);
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          for (final line in lines)
            if (line.startsWith('# '))
              Text(
                line,
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontFamilyFallback: const ['SF Mono', 'Menlo', 'monospace'],
                  fontSize: 12,
                  height: 1.625,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                ),
              )
            else if (line.isNotEmpty)
              _paragraph(line, style),
        ],
      ),
    );
  }

  Widget _paragraph(String line, TextStyle style) {
    final marker = _marker.firstMatch(line);
    final body = line.substring(marker?.end ?? 0);
    final spans = <InlineSpan>[];
    var start = 0;
    for (final match in _bold.allMatches(body)) {
      spans.add(TextSpan(text: body.substring(start, match.start)));
      spans.add(
        TextSpan(
          text: match[1],
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      );
      start = match.end;
    }
    spans.add(TextSpan(text: body.substring(start)));
    final text = Text.rich(TextSpan(children: spans), style: style);
    if (marker == null) return text;
    final token = marker[1]!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(token.endsWith('.') ? '$token ' : '•  ', style: style),
        Expanded(child: text),
      ],
    );
  }
}
