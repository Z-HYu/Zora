import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:zora_flutter/ui/components/palette.dart';

class ComposerAddMenu extends StatefulWidget {
  const ComposerAddMenu({
    super.key,
    required this.onUploadImage,
    required this.onAttachFile,
    required this.onToggleImageMode,
    required this.imageMode,
  });

  final VoidCallback onUploadImage;
  final VoidCallback onAttachFile;
  final VoidCallback? onToggleImageMode;
  final bool imageMode;

  @override
  State<ComposerAddMenu> createState() => _ComposerAddMenuState();
}

class _ComposerAddMenuState extends State<ComposerAddMenu> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ZoraPalette.of(context);
    final colors = palette.colors;

    Widget action(IconData icon, String label, VoidCallback? onPressed) {
      return MenuItemButton(
        onPressed: onPressed,
        style: ButtonStyle(
          alignment: AlignmentDirectional.centerStart,
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: const WidgetStatePropertyAll(Size(164, 34)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          overlayColor: WidgetStatePropertyAll(palette.low),
          foregroundColor: WidgetStatePropertyAll(
            onPressed == null ? colors.mutedForeground : colors.foreground,
          ),
          textStyle: WidgetStatePropertyAll(
            ZoraPalette.label.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: onPressed == null
                  ? colors.mutedForeground
                  : colors.primary,
            ),
            const SizedBox(width: 10),
            Text(label),
          ],
        ),
      );
    }

    return MenuAnchor(
      childFocusNode: _focus,
      alignmentOffset: const Offset(0, 8),
      style: MenuStyle(
        alignment: AlignmentDirectional.bottomStart,
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        backgroundColor: WidgetStatePropertyAll(colors.card),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(10),
        shadowColor: WidgetStatePropertyAll(
          Colors.black.withValues(alpha: .22),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.border),
          ),
        ),
      ),
      menuChildren: [
        action(
          LucideIcons.image,
          context.l10n.runUploadImage,
          widget.onUploadImage,
        ),
        const SizedBox(height: 2),
        action(
          LucideIcons.paperclip,
          context.l10n.runAttachFile,
          widget.onAttachFile,
        ),
        const SizedBox(height: 2),
        action(
          Icons.auto_fix_high_outlined,
          widget.imageMode
              ? context.l10n.runExitDirectImage
              : context.l10n.runGenerateImage,
          widget.onToggleImageMode,
        ),
      ],
      builder: (context, menu, _) => Semantics(
        expanded: menu.isOpen,
        child: IconButton(
          focusNode: _focus,
          tooltip: menu.isOpen
              ? context.l10n.runCloseAddMenu
              : context.l10n.runAddMedia,
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(32),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.zero,
            shape: const CircleBorder(),
            backgroundColor: colors.card,
            foregroundColor: colors.foreground,
            // Let Material apply translucent ink for hover, focus and press.
            // An opaque hover layer can mask the glyph when the menu takes focus.
            overlayColor: colors.primary,
            side: BorderSide(color: colors.border),
          ),
          icon: AnimatedRotation(
            turns: menu.isOpen ? .125 : 0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(LucideIcons.plus, size: 16),
          ),
        ),
      ),
    );
  }
}
