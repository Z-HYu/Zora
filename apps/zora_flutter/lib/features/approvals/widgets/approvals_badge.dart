/// 顶栏「N 个审批挂起」角标。
///
/// # 本文件包含
/// - 计数展示；count≤0 时占位为 [SizedBox.shrink]
/// - 可选 [onTap]（打开 [showApprovalsSheet]）
///
/// # 未来扩展
/// - 脉冲动画 / 不同 risk 颜色
/// - 无障碍语义：Semantics label
library;

import 'package:flutter/material.dart';

/// Compact header chip showing pending approval count.
class ApprovalsBadge extends StatelessWidget {
  final int count;
  final VoidCallback? onTap;

  const ApprovalsBadge({
    super.key,
    required this.count,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
          ),
          child: Text(
            '$count 个审批挂起',
            style: const TextStyle(
              fontSize: 10,
              color: Colors.amber,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
