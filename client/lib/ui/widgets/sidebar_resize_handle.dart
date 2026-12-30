import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../components/palette.dart';
import '../shell_layout.dart';

/// 侧栏拖拽手柄控制的边栏方位。
///
/// [left] 向右拖拽增大宽度；[right] 向左拖拽增大宽度。
enum SidebarResizeSide { left, right }

/// 桌面侧栏垂直拖拽调整手柄。
///
/// 提供 8px 宽命中槽、悬停/拖拽态垂直指示条，以及通过 [OverlayPortal] 渲染于相邻面板之上的
/// 浮动宽度胶囊（仅在拖拽期间显示，结束后按 120ms 淡出）。双击手柄触发 [onReset] 恢复默认宽度。
class SidebarResizeHandle extends StatefulWidget {
  const SidebarResizeHandle({
    super.key,
    required this.side,
    required this.width,
    required this.minWidth,
    required this.maxWidth,
    required this.onChanged,
    this.onChangeEnd,
    required this.onReset,
    required this.semanticLabel,
    required this.tooltip,
  });

  /// 手柄控制的侧栏方位。
  final SidebarResizeSide side;

  /// 受控侧栏当前实际渲染宽度（逻辑像素）。
  final double width;

  /// 本次拖拽允许的最小宽度（逻辑像素）。
  final double minWidth;

  /// 本次拖拽允许的最大宽度（逻辑像素）。
  final double maxWidth;

  /// 拖拽过程中宽度发生整数像素变化时的实时回调（通常仅更新内存状态）。
  final ValueChanged<double> onChanged;

  /// 拖拽结束或被取消时的回调，用于执行持久化落盘。
  final ValueChanged<double>? onChangeEnd;

  /// 双击手柄恢复默认宽度时的回调。
  final VoidCallback onReset;

  /// 供无障碍读屏器使用的手柄标签。
  final String semanticLabel;

  /// 悬停提示文案；拖拽过程中会自动隐藏以避免遮挡宽度胶囊。
  final String tooltip;

  @override
  State<SidebarResizeHandle> createState() => _SidebarResizeHandleState();
}

class _SidebarResizeHandleState extends State<SidebarResizeHandle>
    with SingleTickerProviderStateMixin {
  final _layerLink = LayerLink();
  final _overlayController = OverlayPortalController();
  late final AnimationController _pillController;
  late final CurvedAnimation _pillCurve;
  late final Animation<double> _pillScale;

  bool _isHovered = false;
  bool _isDragging = false;
  double _dragStartX = 0;
  double _dragStartWidth = 0;
  double? _lastNotifiedWidth;

  @override
  void initState() {
    super.initState();
    _pillController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );
    _pillCurve = CurvedAnimation(parent: _pillController, curve: Curves.ease);
    _pillScale = Tween<double>(begin: 0.92, end: 1.0).animate(_pillCurve);
    _pillController.addStatusListener(_handlePillStatus);
  }

  @override
  void dispose() {
    _pillController.removeStatusListener(_handlePillStatus);
    _pillCurve.dispose();
    _pillController.dispose();
    super.dispose();
  }

  void _handlePillStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed &&
        !_isDragging &&
        mounted &&
        _overlayController.isShowing) {
      _overlayController.hide();
    }
  }

  void _handleDragStart(DragStartDetails details) {
    Tooltip.dismissAllToolTips();
    _dragStartX = details.globalPosition.dx;
    _dragStartWidth = widget.width;
    _lastNotifiedWidth = widget.width;
    setState(() => _isDragging = true);
    if (!_overlayController.isShowing) {
      _overlayController.show();
    }
    _pillController.forward();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final delta = details.globalPosition.dx - _dragStartX;
    final raw = widget.side == SidebarResizeSide.left
        ? _dragStartWidth + delta
        : _dragStartWidth - delta;
    final low = math.min(widget.minWidth, widget.maxWidth);
    final high = math.max(widget.minWidth, widget.maxWidth);
    final next = raw.clamp(low, high).roundToDouble();
    if (next == _lastNotifiedWidth) return;
    _lastNotifiedWidth = next;
    widget.onChanged(next);
  }

  void _finishDrag() {
    if (!_isDragging) return;
    final finalWidth = _lastNotifiedWidth ?? widget.width;
    setState(() => _isDragging = false);
    _pillController.reverse();
    widget.onChangeEnd?.call(finalWidth);
  }

  Widget _buildOverlayPill(BuildContext context) {
    final follower = Align(
      alignment: Alignment.topLeft,
      child: CompositedTransformFollower(
        link: _layerLink,
        targetAnchor: Alignment.center,
        followerAnchor: Alignment.center,
        showWhenUnlinked: false,
        child: FadeTransition(
          opacity: _pillCurve,
          child: ScaleTransition(
            scale: _pillScale,
            child: _ResizeWidthPill(width: widget.width),
          ),
        ),
      ),
    );
    return Positioned.fill(
      child: _isDragging
          // 拖拽期间锁定全屏水平调整光标，避免指针滑出 8px 手柄后闪烁回默认光标。
          ? MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              hitTestBehavior: HitTestBehavior.opaque,
              child: follower,
            )
          : IgnorePointer(child: follower),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ZoraPalette.of(context);
    final primary = palette.colors.primary;
    // 静止态使用同色零透明度，避免透明黑色在过渡动画中产生发灰伪影。
    final lineColor = _isDragging
        ? primary
        : _isHovered
        ? primary.withValues(alpha: 0.6)
        : primary.withValues(alpha: 0);

    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: _buildOverlayPill,
      child: CompositedTransformTarget(
        link: _layerLink,
        child: Semantics(
          label: widget.semanticLabel,
          value: '${widget.width.round()}px',
          hint: widget.tooltip,
          child: Tooltip(
            // 保持 message 稳定非空，避免 Tooltip 切换空文案短路返回导致拖拽中重建 GestureDetector。
            message: widget.tooltip,
            triggerMode: _isDragging
                ? TooltipTriggerMode.manual
                : TooltipTriggerMode.longPress,
            waitDuration: const Duration(milliseconds: 450),
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              onEnter: (_) => setState(() => _isHovered = true),
              onExit: (_) => setState(() => _isHovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onHorizontalDragStart: _handleDragStart,
                onHorizontalDragUpdate: _handleDragUpdate,
                onHorizontalDragEnd: (_) => _finishDrag(),
                onHorizontalDragCancel: _finishDrag,
                onDoubleTap: widget.onReset,
                child: SizedBox(
                  width: ShellLayout.sidebarResizeHandleWidth,
                  height: double.infinity,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: AnimatedContainer(
                        duration: ZoraPalette.duration,
                        curve: Curves.easeOut,
                        width: _isDragging ? 2.5 : 2.0,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          color: lineColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResizeWidthPill extends StatelessWidget {
  const _ResizeWidthPill({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final palette = ZoraPalette.of(context);
    final colors = palette.colors;
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.foreground,
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: palette.dark ? 0.35 : 0.16),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            '${width.round()}px',
            maxLines: 1,
            softWrap: false,
            style: ZoraPalette.mono.copyWith(
              fontSize: 10,
              height: 1.4,
              color: palette.dark ? colors.background : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
