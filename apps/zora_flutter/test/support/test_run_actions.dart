import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_actions.dart';
import 'package:zora_flutter/features/settings/settings_providers.dart';

import 'fake_agent_transport.dart';

/// Isolated application scope for command and widget tests. The caller owns an
/// injected transport. Otherwise the container creates and disposes a fake.
/// A fixture may replace a single timeline.
class TestRunActions extends RunActions {
  TestRunActions({
    AgentTransport? transport,
    RunRepository? repository,
    bool customTimeline = false,
  }) : this._(
         ProviderContainer(
           retry: (_, _) => null,
           overrides: [
             if (transport != null)
               agentTransportProvider.overrideWithValue(transport)
             else
               agentTransportProvider.overrideWith((ref) {
                 final fake = FakeAgentTransport();
                 ref.onDispose(fake.dispose);
                 return fake;
               }),
             if (repository != null)
               runRepositoryProvider.overrideWithValue(repository),
           ],
         ),
         customTimeline,
       );

  TestRunActions._(this.container, bool customTimeline)
    : super(
        container.read(runProjectionProvider.notifier),
        container.read(runRepositoryProvider),
        container.read(runDraftsProvider.notifier),
        () => container.read(modelCatalogProvider),
      ) {
    container.read(modelCatalogProvider);
    if (customTimeline) {
      fixture = ProviderContainer(
        parent: container,
        overrides: [
          threadTimelineProvider((scope: scope, threadId: 'r'))
              .overrideWith((_) => timelineFor('r')),
        ],
      );
    }
  }

  final ProviderContainer container;
  ProviderContainer? fixture;
  bool _disposed = false;

  Widget wrap(Widget child) =>
      UncontrolledProviderScope(container: fixture ?? container, child: child);

  void updateFixture() => fixture!.invalidate(
    threadTimelineProvider((scope: scope, threadId: 'r')),
  );

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    fixture?.dispose();
    container.dispose();
  }
}
