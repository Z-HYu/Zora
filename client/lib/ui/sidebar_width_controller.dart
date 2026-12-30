import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app_providers.dart';
import 'shell_layout.dart';

part 'sidebar_width_controller.g.dart';

/// 桌面端左右侧栏的偏好宽度快照（单位：逻辑像素）。
typedef SidebarWidths = ({double left, double right});

/// 管理并持久化桌面端左右侧栏的偏好宽度。
///
/// 该控制器为应用级 `keepAlive` 状态，仅记录用户期望的宽度值（已按 [ShellLayout] 静态边界钳制）；
/// 窄窗口下为保证中栏可用宽度而进行的临时压缩由 [ShellLayout.resolveSidebarWidths] 计算，
/// 不会覆盖此处保存的偏好。拖拽过程中传 `persist: false` 仅更新内存状态，松手时再写入
/// [SharedPreferences] 以避免频繁落盘。
@Riverpod(keepAlive: true)
class SidebarWidthController extends _$SidebarWidthController {
  /// 左侧栏宽度在 [SharedPreferences] 中的持久化键。
  static const leftWidthKey = 'desktop_left_sidebar_width';

  /// 右侧栏宽度在 [SharedPreferences] 中的持久化键。
  static const rightWidthKey = 'desktop_right_sidebar_width';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  SidebarWidths build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final storedLeft = prefs.getDouble(leftWidthKey);
    final storedRight = prefs.getDouble(rightWidthKey);
    return (
      left: storedLeft == null
          ? ShellLayout.leftSidebarDefaultWidth
          : ShellLayout.clampLeftSidebarWidth(storedLeft),
      right: storedRight == null
          ? ShellLayout.rightSidebarDefaultWidth
          : ShellLayout.clampRightSidebarWidth(storedRight),
    );
  }

  /// 更新左侧栏偏好宽度。
  ///
  /// [width] 会经 [ShellLayout.clampLeftSidebarWidth] 钳制并取整。
  /// 当 [persist] 为 `true` 时，即使内存值已由拖拽帧提前更新，仍会异步写入 [SharedPreferences]。
  void setLeftWidth(double width, {bool persist = true}) {
    final next = ShellLayout.clampLeftSidebarWidth(width);
    if (state.left != next) {
      state = (left: next, right: state.right);
    }
    if (persist) {
      unawaited(_prefs.setDouble(leftWidthKey, next));
    }
  }

  /// 更新右侧栏偏好宽度。
  ///
  /// [width] 会经 [ShellLayout.clampRightSidebarWidth] 钳制并取整。
  /// 当 [persist] 为 `true` 时，即使内存值已由拖拽帧提前更新，仍会异步写入 [SharedPreferences]。
  void setRightWidth(double width, {bool persist = true}) {
    final next = ShellLayout.clampRightSidebarWidth(width);
    if (state.right != next) {
      state = (left: state.left, right: next);
    }
    if (persist) {
      unawaited(_prefs.setDouble(rightWidthKey, next));
    }
  }

  /// 将左侧栏恢复为默认宽度，并移除持久化记录。
  void resetLeftWidth() {
    const next = ShellLayout.leftSidebarDefaultWidth;
    if (state.left != next) {
      state = (left: next, right: state.right);
    }
    unawaited(_prefs.remove(leftWidthKey));
  }

  /// 将右侧栏恢复为默认宽度，并移除持久化记录。
  void resetRightWidth() {
    const next = ShellLayout.rightSidebarDefaultWidth;
    if (state.right != next) {
      state = (left: state.left, right: next);
    }
    unawaited(_prefs.remove(rightWidthKey));
  }
}
