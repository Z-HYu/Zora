// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sidebar_width_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 管理并持久化桌面端左右侧栏的偏好宽度。
///
/// 该控制器为应用级 `keepAlive` 状态，仅记录用户期望的宽度值（已按 [ShellLayout] 静态边界钳制）；
/// 窄窗口下为保证中栏可用宽度而进行的临时压缩由 [ShellLayout.resolveSidebarWidths] 计算，
/// 不会覆盖此处保存的偏好。拖拽过程中传 `persist: false` 仅更新内存状态，松手时再写入
/// [SharedPreferences] 以避免频繁落盘。

@ProviderFor(SidebarWidthController)
final sidebarWidthControllerProvider = SidebarWidthControllerProvider._();

/// 管理并持久化桌面端左右侧栏的偏好宽度。
///
/// 该控制器为应用级 `keepAlive` 状态，仅记录用户期望的宽度值（已按 [ShellLayout] 静态边界钳制）；
/// 窄窗口下为保证中栏可用宽度而进行的临时压缩由 [ShellLayout.resolveSidebarWidths] 计算，
/// 不会覆盖此处保存的偏好。拖拽过程中传 `persist: false` 仅更新内存状态，松手时再写入
/// [SharedPreferences] 以避免频繁落盘。
final class SidebarWidthControllerProvider
    extends $NotifierProvider<SidebarWidthController, SidebarWidths> {
  /// 管理并持久化桌面端左右侧栏的偏好宽度。
  ///
  /// 该控制器为应用级 `keepAlive` 状态，仅记录用户期望的宽度值（已按 [ShellLayout] 静态边界钳制）；
  /// 窄窗口下为保证中栏可用宽度而进行的临时压缩由 [ShellLayout.resolveSidebarWidths] 计算，
  /// 不会覆盖此处保存的偏好。拖拽过程中传 `persist: false` 仅更新内存状态，松手时再写入
  /// [SharedPreferences] 以避免频繁落盘。
  SidebarWidthControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sidebarWidthControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sidebarWidthControllerHash();

  @$internal
  @override
  SidebarWidthController create() => SidebarWidthController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SidebarWidths value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SidebarWidths>(value),
    );
  }
}

String _$sidebarWidthControllerHash() =>
    r'1648fa056e85fa044fab29ee7de350ef0e37b12d';

/// 管理并持久化桌面端左右侧栏的偏好宽度。
///
/// 该控制器为应用级 `keepAlive` 状态，仅记录用户期望的宽度值（已按 [ShellLayout] 静态边界钳制）；
/// 窄窗口下为保证中栏可用宽度而进行的临时压缩由 [ShellLayout.resolveSidebarWidths] 计算，
/// 不会覆盖此处保存的偏好。拖拽过程中传 `persist: false` 仅更新内存状态，松手时再写入
/// [SharedPreferences] 以避免频繁落盘。

abstract class _$SidebarWidthController extends $Notifier<SidebarWidths> {
  SidebarWidths build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SidebarWidths, SidebarWidths>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SidebarWidths, SidebarWidths>,
              SidebarWidths,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
