import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'palette.dart';

class ZoraSwitch extends StatelessWidget {
  const ZoraSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.showLabel = false,
  });
  final String label;
  final bool value;
  final bool showLabel;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    return Semantics(
      label: showLabel ? null : label,
      child: ShadSwitch(
        value: value,
        enabled: onChanged != null,
        onChanged: onChanged,
        checkedTrackColor: c.primary,
        uncheckedTrackColor: p.dark
            ? c.mutedForeground.withValues(alpha: .42)
            : c.input,
        thumbColor: Colors.white,
        width: 36,
        height: 20,
        margin: 2,
        label: showLabel
            ? Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: value ? c.foreground : c.mutedForeground,
                ),
              )
            : null,
      ),
    );
  }
}

class ZoraCheckbox extends StatelessWidget {
  const ZoraCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    return _ChoiceLabel(
      label: label,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      control: Checkbox(
        value: value,
        onChanged: onChanged == null ? null : (v) => onChanged!(v!),
        fillColor: WidgetStatePropertyAll(value ? c.primary : c.card),
        checkColor: c.primaryForeground,
        side: BorderSide(color: p.controlOutline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

/// Put related options under a single RadioGroup for keyboard navigation.
class ZoraRadio<T> extends StatelessWidget {
  const ZoraRadio({
    super.key,
    required this.value,
    required this.label,
    this.enabled = true,
  });
  final T value;
  final String label;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    final group = RadioGroup.maybeOf<T>(context);
    return _ChoiceLabel(
      label: label,
      onTap: enabled && group != null ? () => group.onChanged(value) : null,
      control: Radio<T>(
        value: value,
        enabled: enabled,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.primary
              : p.controlOutline,
        ),
      ),
    );
  }
}

class _ChoiceLabel extends StatelessWidget {
  const _ChoiceLabel({
    required this.label,
    required this.control,
    required this.onTap,
  });
  final String label;
  final Widget control;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    return MergeSemantics(
      child: Opacity(
        opacity: onTap == null ? ZoraPalette.disabledOpacity : 1,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              SizedBox.square(
                dimension: 18,
                child: Transform.scale(scale: .89, child: control),
              ),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 12.5, color: c.foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
