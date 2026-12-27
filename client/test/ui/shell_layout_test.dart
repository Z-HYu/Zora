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
  });
}
