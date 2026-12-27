/// Settings → 安全：kill switch, audit export, allow/deny summary.
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:zora_flutter/ui/components/components.dart';

class SecurityPanel extends StatelessWidget {
  const SecurityPanel({
    super.key,
    required this.killEngaged,
    required this.denylist,
    this.allowlist,
    this.loading = false,
    this.onToggleKill,
    this.onExport,
    this.exporting = false,
  });

  final bool killEngaged;
  final List<String> denylist;
  final List<String>? allowlist;
  final bool loading;
  final ValueChanged<bool>? onToggleKill;
  final VoidCallback? onExport;
  final bool exporting;

  @override
  Widget build(BuildContext context) {
    final separator = context.l10n.localeName == 'zh' ? '、' : ', ';
    final theme = ShadTheme.of(context);
    final header = theme.colorScheme.foreground;
    final muted = theme.colorScheme.mutedForeground;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.securityPanelTitle,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.securityIntro,
          style: TextStyle(fontSize: 12, color: muted),
        ),
        const SizedBox(height: 32),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.securityKillSwitch,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: header,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    killEngaged
                        ? context.l10n.securityPaused
                        : context.l10n.securityPauseHint,
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ],
              ),
            ),
            ZoraSwitch(
              label: context.l10n.securityEmergencyStop,
              value: killEngaged,
              onChanged: loading ? null : onToggleKill,
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text(
          context.l10n.securityToolPolicy,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          allowlist == null
              ? context.l10n.securityNoAllowlist
              : context.l10n.securityAllowlist(
                  allowlist!.isEmpty
                      ? context.l10n.securityEmpty
                      : allowlist!.join(separator),
                ),
          style: TextStyle(fontSize: 11, color: muted),
        ),
        const SizedBox(height: 4),
        Text(
          denylist.isEmpty
              ? context.l10n.securityNoDenylist
              : context.l10n.securityDenylist(denylist.join(separator)),
          style: TextStyle(fontSize: 11, color: muted),
        ),
        const SizedBox(height: 28),
        Text(
          context.l10n.securityAuditExport,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.securityAuditHint,
          style: TextStyle(fontSize: 11, color: muted),
        ),
        const SizedBox(height: 12),
        ZoraButton(
          small: true,
          loading: exporting,
          onPressed: onExport,
          child: Text(
            exporting
                ? context.l10n.securityExporting
                : context.l10n.securityExportJson,
          ),
        ),
      ],
    );
  }
}
