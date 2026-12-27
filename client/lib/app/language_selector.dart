import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';

import '../ui/components/navigation.dart';
import 'language_provider.dart';

/// Language selection for the General settings page.
class LanguageSelector extends ConsumerWidget {
  const LanguageSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = context.l10n;
    final selection = ref.watch(languageSettingsProvider).preference;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          labels.appLanguage,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ZoraSegments<AppLanguage>(
          value: selection,
          options: {
            AppLanguage.system: labels.appFollowSystem,
            AppLanguage.zh: labels.appChinese,
            AppLanguage.en: labels.appEnglish,
          },
          onChanged: ref.read(languageSettingsProvider.notifier).select,
        ),
      ],
    );
  }
}
