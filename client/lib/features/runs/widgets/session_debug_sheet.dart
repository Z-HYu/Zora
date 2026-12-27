/// Inspect a thread, its individual executions, events and rendered items.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../../../ui/widgets/app_toast.dart';
import '../run_actions.dart';
import '../run_labels.dart';
import '../run_providers.dart';

/// Opens a multi-tab debug dialog bound to [actions] (live updates).
Future<void> showSessionDebugSheet({
  required BuildContext context,
  required RunActions actions,
}) async {
  try {
    // Touch snapshot once so any crash happens before the route is pushed.
    actions.debugSnapshot();
    actions.loadRunRecords();

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 28,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Consumer(
              builder: (context, ref, _) {
                ref.watch(
                  runProjectionProvider.select(
                    (state) => (
                      state.scope,
                      state.selectedThreadId,
                      state.connected,
                      state.workspace,
                      state.runRows,
                      state.byThread.length,
                      state.byThread[state.selectedThreadId],
                    ),
                  ),
                );
                return _SessionDebugPanel(
                  actions: actions,
                  onClose: () => Navigator.of(ctx, rootNavigator: true).pop(),
                );
              },
            ),
          ),
        );
      },
    );
  } catch (e, st) {
    debugPrint('showSessionDebugSheet failed: $e\n$st');
    if (!context.mounted) return;
    AppToast.error(context, context.l10n.runDebugFailed(e));
  }
}

class _SessionDebugPanel extends StatefulWidget {
  final RunActions actions;
  final VoidCallback onClose;

  const _SessionDebugPanel({required this.actions, required this.onClose});

  @override
  State<_SessionDebugPanel> createState() => _SessionDebugPanelState();
}

class _SessionDebugPanelState extends State<_SessionDebugPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  List<String> get _tabLabels => [
    context.l10n.runOverview,
    context.l10n.runThreadRow,
    context.l10n.runEvent,
    context.l10n.runMessages,
    context.l10n.runUiItems,
    'JSON',
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _snap {
    try {
      return widget.actions.debugSnapshot(strings: context.l10n);
    } catch (e, st) {
      debugPrint('debugSnapshot failed: $e\n$st');
      return {
        'error': e.toString(),
        'captured_at': DateTime.now().toIso8601String(),
      };
    }
  }

  String get _json {
    try {
      return widget.actions.debugSnapshotJson(strings: context.l10n);
    } catch (e) {
      return context.l10n.runJsonEncodeFailed(e);
    }
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    AppToast.success(context, context.l10n.runCopied(label));
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final snap = _snap;
    final threadId = (snap['selected_thread'] is Map)
        ? (snap['selected_thread'] as Map)['thread_id']?.toString()
        : null;

    return Material(
      color: theme.colorScheme.background,
      elevation: 12,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 720,
        height: 640,
        decoration: BoxDecoration(
          border: Border.all(color: theme.colorScheme.border),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  Icon(
                    Icons.bug_report_outlined,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.appDebug,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.foreground,
                          ),
                        ),
                        Text(
                          threadId ?? context.l10n.runDebugNoChat,
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ZoraButton(
                    small: true,
                    variant: ZoraButtonVariant.ghost,
                    onPressed: () => _copy(_json, context.l10n.runFullJson),
                    icon: const Icon(Icons.copy_all_outlined, size: 16),
                    child: Text(context.l10n.runCopyAll),
                  ),
                  ZoraIconButton(
                    onPressed: widget.onClose,
                    icon: Icons.close_rounded,
                    iconSize: 18,
                    size: 30,
                    tooltip: context.l10n.runClose,
                  ),
                ],
              ),
            ),
            Material(
              color: theme.colorScheme.background,
              child: ZoraTabs(controller: _tabs, labels: _tabLabels),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _OverviewTab(snap: snap),
                  _ThreadRowTab(snap: snap),
                  _EventsTab(
                    events: (snap['events'] as List?) ?? const [],
                    onCopyEvent: (json) => _copy(json, context.l10n.runEvent),
                  ),
                  _MessagesTab(
                    messages:
                        ((snap['timeline_state'] as Map?)?['messages']
                            as Map?) ??
                        const {},
                  ),
                  _UiItemsTab(
                    items: (snap['timeline_items'] as List?) ?? const [],
                  ),
                  _JsonTab(
                    json: _json,
                    onCopy: () => _copy(_json, context.l10n.runFullJson),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Tabs ──────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  final Map<String, dynamic> snap;
  const _OverviewTab({required this.snap});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    if (snap['error'] != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.l10n.runSnapshotFailed(snap['error'].toString()),
            style: TextStyle(color: theme.colorScheme.destructive),
          ),
        ),
      );
    }
    final conn = snap['connection'] as Map? ?? {};
    final ws = snap['workspace'] as Map? ?? {};
    final sel = snap['selected_thread'] as Map? ?? {};
    final tl = snap['timeline_state'] as Map? ?? {};
    final hist = (tl['event_type_histogram'] as Map?) ?? {};
    final cached = ((ws['cached_timeline_thread_ids'] as List?) ?? const [])
        .map((e) => e.toString())
        .join(', ');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Section(
          title: context.l10n.runDebugFocus,
          child: Text(
            context.l10n.runDebugChecklist,
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _kv(
          theme,
          context.l10n.runCaptureTime,
          snap['captured_at']?.toString() ?? '—',
        ),
        _kv(
          theme,
          'WebSocket',
          (conn['is_connected'] == true ||
                  conn['agent_client_connected'] == true)
              ? context.l10n.appConnected
              : context.l10n.appDisconnected,
        ),
        _kv(
          theme,
          context.l10n.runSelectedChat,
          sel['thread_id']?.toString() ?? context.l10n.runNone,
        ),
        _kv(
          theme,
          context.l10n.runActiveRun,
          ws['active_run_id']?.toString() ?? context.l10n.runNone,
        ),
        _kv(theme, context.l10n.runTitle, sel['title']?.toString() ?? '—'),
        _kv(
          theme,
          context.l10n.runRowStatus,
          context.l10n.statusLabel(sel['status']?.toString()) ??
              sel['status']?.toString() ??
              '—',
        ),
        _kv(theme, context.l10n.runEventCount, '${tl['event_count'] ?? 0}'),
        _kv(
          theme,
          context.l10n.runMessageCount,
          '${(tl['message_ids'] as List?)?.length ?? 0}',
        ),
        _kv(
          theme,
          context.l10n.runDebugTerminal,
          tl['is_terminal'] == true ? context.l10n.runYes : context.l10n.runNo,
        ),
        _kv(
          theme,
          context.l10n.runDebugApprovals,
          '${ws['approvals_count'] ?? 0}',
        ),
        _kv(theme, context.l10n.runDebugThreads, '${ws['threads_count'] ?? 0}'),
        _kv(
          theme,
          context.l10n.runCachedTimelines,
          cached.isEmpty ? '—' : cached,
        ),
        const SizedBox(height: 12),
        _Section(
          title: context.l10n.runEventHistogram,
          child: hist.isEmpty
              ? Text(
                  context.l10n.runNoEvents,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.mutedForeground,
                  ),
                )
              : Column(
                  children: hist.entries
                      .map((e) => _kv(theme, e.key.toString(), '${e.value}'))
                      .toList(),
                ),
        ),
      ],
    );
  }
}

class _ThreadRowTab extends StatelessWidget {
  final Map<String, dynamic> snap;
  const _ThreadRowTab({required this.snap});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final thread = snap['selected_thread'] as Map?;
    final row = thread?['thread_row'];
    final runs = thread?['runs'] as List? ?? const [];
    if (row == null) {
      return Center(
        child: Text(
          context.l10n.runNoSelectedRow,
          style: TextStyle(color: theme.colorScheme.mutedForeground),
        ),
      );
    }
    final map = row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{'value': row};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Section(
          title: context.l10n.runRawThread,
          child: Text(
            context.l10n.runRawThreadHint,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...map.entries.map((e) => _kv(theme, e.key, _fmt(e.value))),
        if (runs.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Section(
            title: context.l10n.runExecutions,
            child: Column(
              children: [
                for (final run in runs.whereType<Map>())
                  _kv(
                    theme,
                    run['id'].toString(),
                    context.l10n.statusLabel(run['status']?.toString()) ??
                        run['status']?.toString() ??
                        '—',
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _EventsTab extends StatelessWidget {
  final List events;
  final void Function(String json) onCopyEvent;

  const _EventsTab({required this.events, required this.onCopyEvent});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    if (events.isEmpty) {
      return Center(
        child: Text(
          context.l10n.runNoChatEvents,
          style: TextStyle(
            color: theme.colorScheme.mutedForeground,
            fontSize: 12,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: events.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final e = Map<String, dynamic>.from(events[i] as Map);
        final type = e['type']?.toString() ?? '?';
        final seq = e['seq'];
        final replay = e['is_replay'] == true;
        return Material(
          color: theme.colorScheme.muted.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                onCopyEvent(const JsonEncoder.withIndent('  ').convert(e)),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          context.l10n.runEventSequence(seq.toString()),
                          style: TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          type,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.foreground,
                          ),
                        ),
                      ),
                      if (replay)
                        Text(
                          context.l10n.runReplayed,
                          style: TextStyle(
                            fontSize: 10,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.runEventMetadata(
                      e['event_id'].toString(),
                      e['source'].toString(),
                      e['created_at'].toString(),
                    ),
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _fmt(e['payload']),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: theme.colorScheme.foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MessagesTab extends StatelessWidget {
  final Map messages;
  const _MessagesTab({required this.messages});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    if (messages.isEmpty) {
      return Center(
        child: Text(
          context.l10n.runNoMessages,
          style: TextStyle(color: theme.colorScheme.mutedForeground),
        ),
      );
    }
    final entries = messages.entries.toList();
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 16),
      itemBuilder: (context, i) {
        final e = entries[i];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              e.key.toString(),
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            SelectableText(
              e.value?.toString() ?? '',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: theme.colorScheme.foreground,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UiItemsTab extends StatelessWidget {
  final List items;
  const _UiItemsTab({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    if (items.isEmpty) {
      return Center(
        child: Text(
          context.l10n.runNoUiItems,
          style: TextStyle(color: theme.colorScheme.mutedForeground),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        final m = Map<String, dynamic>.from(items[i] as Map);
        final kind = m['kind']?.toString() ?? '?';
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${i + 1}.',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$kind  ${_fmt(m)}',
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: theme.colorScheme.foreground,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _JsonTab extends StatelessWidget {
  final String json;
  final VoidCallback onCopy;
  const _JsonTab({required this.json, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: ZoraButton(
            small: true,
            variant: ZoraButtonVariant.ghost,
            onPressed: onCopy,
            icon: const Icon(Icons.copy, size: 14),
            child: Text(context.l10n.runCopy),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: SelectableText(
              json,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.35,
                fontFamily: 'monospace',
                color: theme.colorScheme.foreground,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── helpers ───────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.foreground,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

Widget _kv(ShadThemeData theme, String k, String v) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(
            k,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
        ),
        Expanded(
          child: SelectableText(
            v,
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: theme.colorScheme.foreground,
            ),
          ),
        ),
      ],
    ),
  );
}

String _fmt(dynamic v) {
  if (v == null) return 'null';
  if (v is String) return v;
  try {
    return const JsonEncoder.withIndent('  ').convert(v);
  } catch (_) {
    return v.toString();
  }
}
