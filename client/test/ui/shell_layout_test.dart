import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/ui/shell_layout.dart';

void main() {
  group('ShellLayout', () {
    test('keeps inspector open on a 1280-wide desktop window', () {
      expect(
        ShellLayout.showInspector(
          width: 1280,
          userOpen: true,
          userPinned: false,
        ),
        isTrue,
      );
    });

    test('collapses inspector at 1080p / 150% (~910 wide) until pinned', () {
      expect(
        ShellLayout.showInspector(
          width: 910,
          userOpen: true,
          userPinned: false,
        ),
        isFalse,
      );
      expect(
        ShellLayout.showInspector(width: 910, userOpen: true, userPinned: true),
        isTrue,
      );
    });

    test('hides run list below 840', () {
      expect(ShellLayout.showRunList(1280), isTrue);
      expect(ShellLayout.showRunList(910), isTrue);
      expect(ShellLayout.showRunList(800), isFalse);
    });

    test('compact matches the run-list hide threshold', () {
      expect(ShellLayout.isCompact(390), isTrue);
      expect(ShellLayout.isCompact(839), isTrue);
      expect(ShellLayout.isCompact(840), isFalse);
      expect(ShellLayout.isCompact(1280), isFalse);
    });

    test('clamps sidebar widths and falls back on non-finite values', () {
      expect(ShellLayout.clampLeftSidebarWidth(100), 168);
      expect(ShellLayout.clampLeftSidebarWidth(224.4), 224);
      expect(ShellLayout.clampLeftSidebarWidth(224.6), 225);
      expect(ShellLayout.clampLeftSidebarWidth(500), 360);
      expect(ShellLayout.clampLeftSidebarWidth(double.nan), 224);
      expect(ShellLayout.clampLeftSidebarWidth(double.infinity), 224);

      expect(ShellLayout.clampRightSidebarWidth(100), 220);
      expect(ShellLayout.clampRightSidebarWidth(256.4), 256);
      expect(ShellLayout.clampRightSidebarWidth(315.7), 316);
      expect(ShellLayout.clampRightSidebarWidth(600), 440);
      expect(ShellLayout.clampRightSidebarWidth(double.nan), 256);
      expect(ShellLayout.clampRightSidebarWidth(double.negativeInfinity), 256);
    });

    test('computes fixed chrome width for all sidebar combinations', () {
      expect(
        ShellLayout.desktopFixedChromeWidth(
          showRunList: true,
          showInspector: true,
        ),
        88,
      );
      expect(
        ShellLayout.desktopFixedChromeWidth(
          showRunList: true,
          showInspector: false,
        ),
        80,
      );
      expect(
        ShellLayout.desktopFixedChromeWidth(
          showRunList: false,
          showInspector: true,
        ),
        80,
      );
      expect(
        ShellLayout.desktopFixedChromeWidth(
          showRunList: false,
          showInspector: false,
        ),
        72,
      );
    });

    test('allows full sidebar range on a 1280-wide desktop window', () {
      final resolved = ShellLayout.resolveSidebarWidths(
        viewportWidth: 1280,
        preferredLeft: 360,
        preferredRight: 440,
        showRunList: true,
        showInspector: true,
      );
      expect(resolved.left, 360);
      expect(resolved.right, 440);
      expect(resolved.leftMax, 360);
      expect(resolved.rightMax, 440);
    });

    test('bounds max drag width and compresses extremes at 910 with pinned inspector', () {
      // 910 - 88(fixed) - 320(centralMin) = 502 预算；默认值 224 + 256 = 480 不触发压缩。
      final defaults = ShellLayout.resolveSidebarWidths(
        viewportWidth: 910,
        preferredLeft: 224,
        preferredRight: 256,
        showRunList: true,
        showInspector: true,
      );
      expect(defaults.left, 224);
      expect(defaults.right, 256);
      expect(defaults.leftMax, 246);
      expect(defaults.rightMax, 278);

      final extreme = ShellLayout.resolveSidebarWidths(
        viewportWidth: 910,
        preferredLeft: 360,
        preferredRight: 440,
        showRunList: true,
        showInspector: true,
      );
      expect(extreme.left + extreme.right, lessThanOrEqualTo(502));
      expect(
        extreme.left,
        greaterThanOrEqualTo(ShellLayout.leftSidebarMinWidth),
      );
      expect(
        extreme.right,
        greaterThanOrEqualTo(ShellLayout.rightSidebarMinWidth),
      );
    });

    test('compresses extreme widths at 840 with pinned inspector to protect central pane', () {
      // 840 - 88 - 320 = 432 预算。
      final extreme = ShellLayout.resolveSidebarWidths(
        viewportWidth: 840,
        preferredLeft: 360,
        preferredRight: 440,
        showRunList: true,
        showInspector: true,
      );
      expect(extreme.left + extreme.right, lessThanOrEqualTo(432));
      expect(
        extreme.left,
        greaterThanOrEqualTo(ShellLayout.leftSidebarMinWidth),
      );
      expect(
        extreme.right,
        greaterThanOrEqualTo(ShellLayout.rightSidebarMinWidth),
      );
    });

    test('allows full left max at 840 when inspector is collapsed', () {
      // 840 - 80 - 320 = 440 预算，足以容纳左侧栏最大 360px。
      final resolved = ShellLayout.resolveSidebarWidths(
        viewportWidth: 840,
        preferredLeft: 360,
        preferredRight: 440,
        showRunList: true,
        showInspector: false,
      );
      expect(resolved.left, 360);
      expect(resolved.leftMax, 360);
      expect(resolved.right, 440);
      expect(resolved.rightMax, 440);
    });
  });
}
