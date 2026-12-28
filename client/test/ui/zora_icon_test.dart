import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/ui/components/icons/zora_icon.dart';

class _IconCanvas extends TestRecordingCanvas {
  late final Path path;
  late final Paint paint;

  @override
  void drawPath(Path path, Paint paint) {
    this.path = path;
    this.paint = paint;
  }
}

void main() {
  const sage = Color(0xff4b6649);

  testWidgets('Zora glyphs have visible paths and round strokes', (
    tester,
  ) async {
    for (final icon in ZoraIcons.values) {
      await tester.pumpWidget(Center(child: ZoraIcon(icon, size: 24)));
      final painter = tester
          .widget<CustomPaint>(find.byType(CustomPaint))
          .painter!;
      final canvas = _IconCanvas();
      painter.paint(canvas, const Size.square(24));
      expect(canvas.path.computeMetrics(), isNotEmpty, reason: icon.name);
      if (icon == ZoraIcons.more || icon == ZoraIcons.workspaceFilled) {
        expect(canvas.paint.style, PaintingStyle.fill);
      } else {
        expect(canvas.paint.style, PaintingStyle.stroke);
        expect(canvas.paint.strokeWidth, closeTo(1.8, 0.001));
        expect(canvas.paint.strokeCap, StrokeCap.round);
        expect(canvas.paint.strokeJoin, StrokeJoin.round);
      }
    }
  });

  testWidgets(
    'the menu trigger inherits its size and tint and paints three solid dots',
    (tester) async {
      await tester.pumpWidget(
        const IconTheme(
          data: IconThemeData(size: 14, color: sage),
          child: Center(child: ZoraIcon(ZoraIcons.more)),
        ),
      );
      final icon = find.byType(ZoraIcon);
      expect(tester.getSize(icon), const Size.square(14));
      expect(
        tester.renderObject(icon),
        paints
          ..scale(x: 14 / 24)
          ..path(
            style: PaintingStyle.fill,
            color: sage,
            includes: const [Offset(5, 12), Offset(12, 12), Offset(19, 12)],
            excludes: const [Offset(8, 12), Offset(16, 12)],
          ),
      );
    },
  );

  testWidgets(
    'explicit icon overrides work in a larger button and expose a label',
    (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox.square(
              dimension: 32,
              child: ZoraIcon(
                ZoraIcons.add,
                size: 16,
                color: sage,
                strokeWidth: 2,
                semanticLabel: 'New chat',
              ),
            ),
          ),
        ),
      );
      final glyph = find.byType(CustomPaint);
      expect(tester.getSize(glyph), const Size.square(16));
      expect(tester.getCenter(glyph), tester.getCenter(find.byType(ZoraIcon)));
      expect(
        tester.renderObject(glyph),
        paints..path(strokeWidth: 2, color: sage),
      );
      expect(find.bySemanticsLabel('New chat'), findsOneWidget);
    },
  );
}
