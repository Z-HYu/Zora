import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../model_parameters.dart';
import 'settings_surfaces.dart';

class ModelParameterFields extends StatelessWidget {
  const ModelParameterFields({
    super.key,
    required this.parameters,
    required this.onChanged,
    this.notice,
  });

  final ModelParameters parameters;
  final void Function(String name, Object value) onChanged;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final palette = SettingsSurfacePalette.of(context);
    final l10n = context.l10n;
    if (parameters.fields.isEmpty && notice == null) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.outline.withValues(alpha: .6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 16, color: palette.primary),
              const SizedBox(width: 6),
              Text(
                l10n.settingsModelParameters,
                style: TextStyle(
                  color: palette.foreground,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                notice!,
                style: TextStyle(fontSize: 12, color: palette.mutedForeground),
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 500 ? 2 : 1;
              return Wrap(
                spacing: 12,
                children: [
                  for (final name in parameters.fields.keys)
                    SizedBox(
                      width: (constraints.maxWidth - (cols - 1) * 12) / cols,
                      child: _control(name, palette, l10n),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _control(
    String name,
    SettingsSurfacePalette palette,
    AppLocalizations l10n,
  ) {
    final labels = {
      'auto': l10n.settingsParamAuto,
      'on': l10n.settingsParamOn,
      'off': l10n.settingsParamOff,
      'low': l10n.settingsParamLow,
      'medium': l10n.settingsParamMedium,
      'high': l10n.settingsParamHigh,
      'max': l10n.settingsParamMax,
    };

    final field = parameters.fields[name]!;
    final value = parameters.values[name];
    final title = switch (name) {
      'size' => l10n.settingsParamSize,
      'count' => l10n.settingsParamCount,
      'quality' => l10n.settingsParamQuality,
      'aspectRatio' => l10n.settingsParamAspect,
      'thinking' => l10n.settingsParamThinking,
      'reasoningEffort' => l10n.settingsParamEffort,
      _ => field['title']?.toString() ?? name,
    };
    final description = parameters.parameterDescription(name, l10n);
    final resolutions = field['resolutions'];
    final disabled =
        name == 'reasoningEffort' && parameters.values['thinking'] == 'off';
    final choices = field['enum'];
    final min = field['minimum'];
    final max = field['maximum'];
    final options = choices is List
        ? choices.cast<Object>()
        : min is int && max is int && max >= min && max - min <= 20
        ? List<Object>.generate(max - min + 1, (index) => index + min)
        : null;
    String label(Object option) {
      final resolution = resolutions is Map ? resolutions[option] : null;
      if (resolution != null) {
        return '$option  ·  ${resolution.toString().replaceAll("x", "×")}';
      }
      return labels[option] ?? option.toString();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: palette.foreground,
            ),
          ),
          const SizedBox(height: 6),
          if (options != null)
            ZoraSelect<Object>(
              inputKey: ValueKey('model-param-$name'),
              value: value,
              options: options,
              label: label,
              error: parameters.errorFor(name, l10n),
              onChanged: disabled
                  ? null
                  : (choice) {
                      if (choice != null) onChanged(name, choice);
                    },
            )
          else
            ZoraField(
              key: ValueKey('model-param-$name'),
              initialValue: value?.toString() ?? '',
              error: parameters.errorFor(name, l10n),
              onChanged: (text) => onChanged(
                name,
                field['type'] == 'integer' ? int.tryParse(text) ?? text : text,
              ),
            ),
          if (description != null && parameters.errorFor(name, l10n) == null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                description,
                style: TextStyle(
                  fontSize: 11.5,
                  color: palette.mutedForeground,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
