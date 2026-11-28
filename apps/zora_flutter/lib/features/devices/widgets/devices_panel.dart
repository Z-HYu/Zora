/// 设置 → 设备：本机 Node、配对码 / QR、已配对 Control。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/shell_layout.dart';
import '../../../ui/widgets/app_toast.dart';
import '../devices_view_model.dart';

class DevicesPanel extends StatefulWidget {
  final DevicesViewModel? viewModel;

  const DevicesPanel({super.key, this.viewModel});

  @override
  State<DevicesPanel> createState() => _DevicesPanelState();
}

class _DevicesPanelState extends State<DevicesPanel> {
  late final DevicesViewModel _vm;
  final _codeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm = widget.viewModel ?? DevicesViewModel();
    _vm.addListener(_onChanged);
  }

  @override
  void dispose() {
    _vm.removeListener(_onChanged);
    _codeController.dispose();
    if (widget.viewModel == null) _vm.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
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
        if (_vm.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _vm.error!,
              style: TextStyle(color: theme.colorScheme.destructive, fontSize: 12),
            ),
          ),
        _nodeCard(theme, header, muted),
        const SizedBox(height: 16),
        if (compact) _phonePairForm(theme) else _desktopPairing(theme, header, muted),
        const SizedBox(height: 20),
        Text(
          '已配对设备',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: header),
        ),
        const SizedBox(height: 8),
        if (_vm.clients.isEmpty)
          Text('还没有配对的 Control。', style: TextStyle(fontSize: 12, color: muted))
        else
          ..._vm.clients.map((c) => _clientTile(theme, header, muted, c)),
      ],
    );
  }

  Widget _nodeCard(ShadThemeData theme, Color header, Color muted) {
    final node = _vm.node;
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
          _pill('在线', Colors.green),
        ],
      ),
    );
  }

  Widget _desktopPairing(ShadThemeData theme, Color header, Color muted) {
    final code = _vm.pairingCode;
    final qr = _vm.qrPayload;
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
          ShadButton(
            size: ShadButtonSize.sm,
            onPressed: _vm.startPairing,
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
                      TextButton(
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

  Widget _phonePairForm(ShadThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _vm.isPaired ? '已配对到桌面 Node' : '输入桌面显示的 6 位配对码',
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
              child: ShadInput(
                controller: _codeController,
                placeholder: const Text('123456'),
              ),
            ),
            const SizedBox(width: 8),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () => _vm.submitCode(_codeController.text),
              child: const Text('配对'),
            ),
          ],
        ),
        if (_vm.isPaired)
          TextButton(
            onPressed: _vm.forgetPairing,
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
          _pill(online ? '在线' : '离线', online ? Colors.green : muted),
          IconButton(
            tooltip: '撤销配对',
            icon: Icon(Icons.link_off, size: 16, color: muted),
            onPressed: id.isEmpty ? null : () => _vm.revoke(id),
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
