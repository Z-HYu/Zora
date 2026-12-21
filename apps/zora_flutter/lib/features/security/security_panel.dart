/// Settings → 安全：kill switch, audit export, allow/deny summary.
library;

import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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
    final theme = ShadTheme.of(context);
    final header = theme.colorScheme.foreground;
    final muted = theme.colorScheme.mutedForeground;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '安全',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '暂停全部自动化、导出审计日志。远程命令使用签名密文信封，中继看不到正文。',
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
                    '全局 Kill Switch',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: header,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    killEngaged
                        ? '已暂停全部工具与桌面自动化。对话仍可进行。'
                        : '开启后立即中止进行中的工具调用，并拒绝新的自动化。',
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ],
              ),
            ),
            ZoraSwitch(
              label: '紧急停止',
              value: killEngaged,
              onChanged: loading ? null : onToggleKill,
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text(
          '工具策略',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          allowlist == null
              ? '允许列表未启用，除拒绝列表外均可按风险等级执行。'
              : '允许列表：${allowlist!.isEmpty ? '（空）' : allowlist!.join('、')}',
          style: TextStyle(fontSize: 11, color: muted),
        ),
        const SizedBox(height: 4),
        Text(
          denylist.isEmpty ? '拒绝列表为空。' : '拒绝列表：${denylist.join('、')}',
          style: TextStyle(fontSize: 11, color: muted),
        ),
        const SizedBox(height: 28),
        Text(
          '审计导出',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: header,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '导出前会脱敏 token、API key 与私钥。仅本机管理员可导出。',
          style: TextStyle(fontSize: 11, color: muted),
        ),
        const SizedBox(height: 12),
        ZoraButton(
          small: true,
          loading: exporting,
          onPressed: onExport,
          child: Text(exporting ? '导出中…' : '导出审计 JSON'),
        ),
      ],
    );
  }
}
