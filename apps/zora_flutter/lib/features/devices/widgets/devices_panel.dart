/// 设置 → 设备：本机 Node、配对码 / QR、已配对 Control。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../agent_client/agent_transport.dart';
import '../../../app/connection_provider.dart';
import '../../../ui/shell_layout.dart';
import '../../../ui/widgets/app_toast.dart';
import '../../../ui/widgets/connection_status_label.dart';
import '../devices_providers.dart';

class DevicesPanel extends ConsumerStatefulWidget {
  const DevicesPanel({super.key});

  @override
  ConsumerState<DevicesPanel> createState() => _DevicesPanelState();
}

class _DevicesPanelState extends ConsumerState<DevicesPanel> {
  final _codeController = TextEditingController();
  DeviceSession get _actions => ref.read(deviceSessionProvider.notifier);

  @override
  void initState() {
    super.initState();
    ref.listenManual(connectionProvider, (previous, current) {
      if (current.phase == ConnectionPhase.connected &&
          (previous == null || !ref.read(deviceSessionProvider).isPaired)) {
        _actions.refresh();
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(deviceSessionProvider);
    final theme = ShadTheme.of(context);
    final header = theme.colorScheme.foreground;
    final muted = theme.colorScheme.mutedForeground;
    final compact = ShellLayout.isCompact(MediaQuery.sizeOf(context).width);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '本地 Node 与已配对 Control',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '手机扫描桌面二维码或输入 6 位配对码。配对后手机下令，桌面 Node 执行，审批会回到这台 Control。',
          style: TextStyle(fontSize: 12, color: muted),
        ),
        const SizedBox(height: 20),
        if (session.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              session.error!,
              style: TextStyle(
                color: theme.colorScheme.destructive,
                fontSize: 12,
              ),
            ),
          ),
        _nodeCard(session, theme, header, muted),
        const SizedBox(height: 16),
        if (compact)
          _phonePairForm(session, theme)
        else
          _desktopPairing(session, theme, header, muted),
        const SizedBox(height: 20),
        Text(
          '已配对设备',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 8),
        if (session.clients.isEmpty)
          Text('还没有配对的 Control。', style: TextStyle(fontSize: 12, color: muted))
        else
          ...session.clients.map((c) => _clientTile(theme, header, muted, c)),
      ],
    );
  }

  Widget _nodeCard(
    DeviceState session,
    ShadThemeData theme,
    Color header,
    Color muted,
  ) {
    final node = session.node;
    final name = node?['name']?.toString() ?? '本机 Node';
    final url = node?['url']?.toString() ?? '';
    final id = node?['deviceId']?.toString() ?? '';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Row(
        children: [
          Icon(Icons.laptop, color: theme.colorScheme.primary, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: header,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  url.isEmpty ? id : url,
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          ),
          const Flexible(child: ConnectionStatusLabel()),
        ],
      ),
    );
  }

  Widget _desktopPairing(
    DeviceState session,
    ShadThemeData theme,
    Color header,
    Color muted,
  ) {
    final offer = ref.watch(pairingOfferProvider);
    final code = offer?.code;
    final qr = offer?.qrPayload;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '把手机配到这台 Node',
            style: TextStyle(fontWeight: FontWeight.bold, color: header),
          ),
          const SizedBox(height: 8),
          ZoraButton(
            small: true,
            onPressed: session.isConnected
                ? () => ref.read(pairingOfferProvider.notifier).generate()
                : null,
            child: Text(code == null ? '生成配对码' : '刷新配对码'),
          ),
          if (code != null) ...[
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (qr != null)
                  QrImageView(
                    data: qr,
                    size: 140,
                    backgroundColor: Colors.white,
                  ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        code,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 4,
                          color: header,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '5 分钟内有效。手机在设置 → 设备里输入这对数字。',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                      ZoraButton(
                        variant: ZoraButtonVariant.ghost,
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: code));
                          AppToast.success(context, '已复制配对码');
                        },
                        child: const Text('复制'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _phonePairForm(DeviceState session, ShadThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          session.isPaired ? '已配对到桌面 Node' : '输入桌面显示的 6 位配对码',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ZoraField(controller: _codeController, hint: '123456'),
            ),
            const SizedBox(width: 8),
            ZoraButton(
              small: true,
              onPressed: session.isConnected
                  ? () => _actions.submitCode(_codeController.text)
                  : null,
              child: const Text('配对'),
            ),
          ],
        ),
        if (session.isPaired)
          ZoraButton(
            variant: ZoraButtonVariant.danger,
            onPressed: _actions.forgetPairing,
            child: const Text('解除配对'),
          ),
      ],
    );
  }

  Widget _clientTile(
    ShadThemeData theme,
    Color header,
    Color muted,
    Map<String, dynamic> client,
  ) {
    final name = client['name']?.toString() ?? 'Control';
    final id = client['clientId']?.toString() ?? '';
    final online = client['online'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Row(
        children: [
          Icon(
            Icons.smartphone,
            size: 18,
            color: online ? theme.colorScheme.primary : muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: header,
                  ),
                ),
                Text(id, style: TextStyle(fontSize: 10, color: muted)),
              ],
            ),
          ),
          ZoraBadge(
            online ? '在线' : '离线',
            tone: online ? ZoraTone.success : ZoraTone.neutral,
            dot: true,
          ),
          ZoraIconButton(
            tooltip: '撤销配对',
            icon: Icons.link_off,
            onPressed: id.isEmpty ? null : () => _actions.revoke(id),
          ),
        ],
      ),
    );
  }
}
