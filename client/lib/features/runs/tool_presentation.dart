import 'dart:convert';

/// Tool status describes the lifecycle. Presentation determines where its output belongs.
enum ToolPresentation {
  standard,
  imageGeneration,
  screenCapture;

  static ToolPresentation forName(Object? name) => switch (name) {
    // 回放旧记录时仍需识别带点的工具名。
    'image_generate' || 'image.generate' => imageGeneration,
    'screen_capture' || 'screen.capture' => screenCapture,
    _ => standard,
  };
}

/// The runtime sends the resolved size. Older events only contain the tool arguments.
class ImageGenerationLayout {
  const ImageGenerationLayout({
    this.width,
    this.height,
    this.ratio,
    this.count = 1,
  });

  final int? width;
  final int? height;
  final double? ratio;
  final int count;

  double get aspectRatio =>
      width != null && height != null ? width! / height! : ratio ?? 1;

  String? get dimensions =>
      width == null || height == null ? null : '$width×$height';

  static final _size = RegExp(
    r'^(\d{1,6})\s*[x×*]\s*(\d{1,6})$',
    caseSensitive: false,
  );
  static final _ratio = RegExp(r'^(\d{1,5}):(\d{1,5})$');

  factory ImageGenerationLayout.parse(Object? value) {
    if (value is String) {
      try {
        value = jsonDecode(value);
      } on FormatException {
        // An args_delta may still be incomplete.
        return const ImageGenerationLayout();
      }
    }
    if (value is! Map) return const ImageGenerationLayout();
    final size = _size.firstMatch(value['size']?.toString().trim() ?? '');
    final width = int.tryParse(value['width']?.toString() ?? size?[1] ?? '');
    final height = int.tryParse(value['height']?.toString() ?? size?[2] ?? '');
    final pixels = width != null && width > 0 && height != null && height > 0;
    final aspect = _ratio.firstMatch(
      (value['aspect_ratio'] ?? value['aspectRatio'] ?? '').toString(),
    );
    final w = int.tryParse(aspect?[1] ?? '') ?? 0;
    final h = int.tryParse(aspect?[2] ?? '') ?? 0;
    final count = int.tryParse((value['count'] ?? value['n']).toString()) ?? 1;
    return ImageGenerationLayout(
      width: pixels ? width : null,
      height: pixels ? height : null,
      ratio: w > 0 && h > 0 ? w / h : null,
      count: count.clamp(1, 4),
    );
  }
}
