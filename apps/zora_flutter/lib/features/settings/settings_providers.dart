import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../app/app_providers.dart';
import 'settings_repository.dart';

part 'settings_providers.g.dart';

/// Borrows the same transport and preference store used during bootstrap.
/// Constructing this gateway never initiates a connection or a subscription.
@Riverpod(keepAlive: true)
SettingsRepository settingsRepository(Ref ref) => SettingsRepository(
  transport: ref.watch(agentTransportProvider),
  preferences: ref.watch(sharedPreferencesProvider),
);
