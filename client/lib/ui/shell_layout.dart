/// Chrome breakpoints. Values are logical pixels.
///
/// Compact (< 840) is a single-column Control shell with bottom tabs.
/// Above that, desktop chrome applies: run list at ≥ 840, inspector at ≥ 1100
/// (or pinned). 1080p @ 150% ≈ 1280×720 at the default window size;
/// a 1366-wide laptop at 150% is ≈ 910 wide — inspector must collapse.
library;

import 'dart:math' as math;

/// Bottom-tab destinations on the compact Control shell.
enum CompactTab { control, runs, approvals, skills, settings }

/// 经视口空间与中栏最小宽度约束后的桌面侧栏布局结果（单位：逻辑像素）。
///
/// [leftMax] 与 [rightMax] 表示保持另一侧栏当前宽度不变时，当前拖拽手柄允许达到的最大宽度。
typedef ResolvedSidebarWidths = ({
  double left,
  double right,
  double leftMax,
  double rightMax,
});

/// Pure responsive layout policy; widths are logical pixels.
/// Reads user flags without changing panel state.
abstract final class ShellLayout {
  /// Below this, the right inspector starts closed (user can still pin it).
  static const inspectorMinWidth = 1100.0;

  /// Below this, the run list is hidden so the chat pane stays usable.
  static const runListMinWidth = 840.0;

  /// Below this, [ZoraAppShell] swaps to [CompactChrome] + bottom tabs.
  /// Same value as [runListMinWidth]: a phone never sees a broken desktop
  /// without its sidebar.
  static const compactMaxWidth = runListMinWidth;

  /// 桌面侧栏拖拽手柄命中槽宽度，与原中栏卡片水平间距保持一致以实现零位移嵌入。
  static const sidebarResizeHandleWidth = 8.0;

  /// 左侧会话列表默认宽度。
  static const leftSidebarDefaultWidth = 224.0;

  /// 左侧会话列表最小宽度。
  static const leftSidebarMinWidth = 168.0;

  /// 左侧会话列表最大宽度。
  static const leftSidebarMaxWidth = 360.0;

  /// 右侧检查器默认宽度（保留现有布局宽度 256px）。
  static const rightSidebarDefaultWidth = 256.0;

  /// 右侧检查器最小宽度。
  static const rightSidebarMinWidth = 220.0;

  /// 右侧检查器最大宽度。
  static const rightSidebarMaxWidth = 440.0;

  /// 桌面中栏工作区保留的最小宽度，避免窄窗拖拽或固定右侧栏时发生溢出。
  static const centralMinWidth = 320.0;

  /// Whether [width] uses compact navigation.
  static bool isCompact(double width) => width < compactMaxWidth;

  /// Closed remains hidden; open is visible on wide layouts or when pinned
  /// on narrow layouts. Does not mutate the user flags.
  static bool showInspector({
    required double width,
    required bool userOpen,
    required bool userPinned,
  }) {
    if (!userOpen) return false;
    if (width >= inspectorMinWidth) return true;
    return userPinned;
  }

  /// Whether the desktop run list fits at [width].
  static bool showRunList(double width) => width >= runListMinWidth;

  /// 将左侧栏偏好宽度钳制到 [[leftSidebarMinWidth], [leftSidebarMaxWidth]] 并取整。
  ///
  /// 非有限值（如 `NaN` 或无穷大）会回退到 [leftSidebarDefaultWidth]。
  static double clampLeftSidebarWidth(double width) {
    if (!width.isFinite) return leftSidebarDefaultWidth;
    return width
        .clamp(leftSidebarMinWidth, leftSidebarMaxWidth)
        .roundToDouble();
  }

  /// 将右侧栏偏好宽度钳制到 [[rightSidebarMinWidth], [rightSidebarMaxWidth]] 并取整。
  ///
  /// 非有限值（如 `NaN` 或无穷大）会回退到 [rightSidebarDefaultWidth]。
  static double clampRightSidebarWidth(double width) {
    if (!width.isFinite) return rightSidebarDefaultWidth;
    return width
        .clamp(rightSidebarMinWidth, rightSidebarMaxWidth)
        .roundToDouble();
  }

  /// 计算桌面端除左/中/右面板主体外的固定横向占用宽度（包含导航轨、边距与手柄槽）。
  static double desktopFixedChromeWidth({
    required bool showRunList,
    required bool showInspector,
  }) {
    return 8.0 +
        48.0 +
        (showRunList ? 8.0 + sidebarResizeHandleWidth : 8.0) +
        (showInspector ? sidebarResizeHandleWidth + 8.0 : 8.0);
  }

  /// 在不修改用户持久化偏好的前提下，根据当前 [viewportWidth] 解析左右侧栏实际渲染宽度。
  ///
  /// 当窗口较窄导致偏好宽度之和挤占 [centralMinWidth] 时，按余量比例动态压缩有效宽度；
  /// 窗口重新变宽后会自然恢复到用户偏好宽度。
  static ResolvedSidebarWidths resolveSidebarWidths({
    required double viewportWidth,
    required double preferredLeft,
    required double preferredRight,
    required bool showRunList,
    required bool showInspector,
  }) {
    var left = clampLeftSidebarWidth(preferredLeft);
    var right = clampRightSidebarWidth(preferredRight);
    final fixed = desktopFixedChromeWidth(
      showRunList: showRunList,
      showInspector: showInspector,
    );
    final budget = math.max(0.0, viewportWidth - fixed - centralMinWidth);

    if (showRunList && !showInspector) {
      final double leftMax;
      if (budget < leftSidebarMinWidth) {
        left = math.min(left, budget).floorToDouble();
        leftMax = left;
      } else {
        leftMax = math.min(leftSidebarMaxWidth, budget).floorToDouble();
        left = left.clamp(leftSidebarMinWidth, leftMax).roundToDouble();
      }
      return (
        left: left,
        right: right,
        leftMax: leftMax,
        rightMax: rightSidebarMaxWidth,
      );
    }

    if (!showRunList && showInspector) {
      final double rightMax;
      if (budget < rightSidebarMinWidth) {
        right = math.min(right, budget).floorToDouble();
        rightMax = right;
      } else {
        rightMax = math.min(rightSidebarMaxWidth, budget).floorToDouble();
        right = right.clamp(rightSidebarMinWidth, rightMax).roundToDouble();
      }
      return (
        left: left,
        right: right,
        leftMax: leftSidebarMaxWidth,
        rightMax: rightMax,
      );
    }

    if (showRunList && showInspector) {
      const minTotal = leftSidebarMinWidth + rightSidebarMinWidth;
      if (left + right > budget) {
        if (budget <= minTotal) {
          if (budget <= 0) {
            left = 0;
            right = 0;
          } else {
            left = (budget * (leftSidebarMinWidth / minTotal)).floorToDouble();
            right = math.max(0.0, budget - left).floorToDouble();
          }
        } else {
          final excess = (left + right) - budget;
          final leftSlack = left - leftSidebarMinWidth;
          final rightSlack = right - rightSidebarMinWidth;
          final totalSlack = leftSlack + rightSlack;
          left = (left - excess * (leftSlack / totalSlack))
              .floorToDouble()
              .clamp(leftSidebarMinWidth, leftSidebarMaxWidth);
          right = (budget - left).floorToDouble().clamp(
            rightSidebarMinWidth,
            rightSidebarMaxWidth,
          );
          if (left + right > budget) {
            left = math
                .max(leftSidebarMinWidth, budget - right)
                .floorToDouble();
          }
        }
      }
      final leftMax = math.min(
        leftSidebarMaxWidth,
        math.max(left, (budget - right).floorToDouble()),
      );
      final rightMax = math.min(
        rightSidebarMaxWidth,
        math.max(right, (budget - left).floorToDouble()),
      );
      return (left: left, right: right, leftMax: leftMax, rightMax: rightMax);
    }

    return (
      left: left,
      right: right,
      leftMax: leftSidebarMaxWidth,
      rightMax: rightSidebarMaxWidth,
    );
  }
}
