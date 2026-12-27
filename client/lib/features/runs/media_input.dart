import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:pasteboard/pasteboard.dart';

import 'run_media.dart';

/// Adapts explicitly user-selected local paths or clipboard media for Composer.
/// Does not dispatch a run, upload content, or perform Agent tool execution.
abstract final class MediaInput {
  /// Normalizes and deduplicates [paths], skips non-files, and returns name,
  /// path, and size. File metadata access can fail; no source file is copied,
  /// uploaded, or deleted.
  static Future<List<PlatformFile>> fromPaths(Iterable<String> paths) async {
    final files = <PlatformFile>[];
    for (final path in paths.map(localMediaPath).nonNulls.toSet()) {
      final stat = await FileStat.stat(path);
      if (stat.type != FileSystemEntityType.file) continue;
      files.add(
        PlatformFile(
          name: path.split(RegExp(r'[/\\]')).last,
          path: path,
          size: stat.size,
        ),
      );
    }
    return files;
  }

  /// Reads clipboard media. Desktop file paths take precedence over images.
  /// Preserves known image encodings or converts to PNG; empty clipboard yields
  /// an empty list. Clipboard, decode, or I/O errors can propagate.
  ///
  /// Stages images in a private temporary directory for asynchronous Runtime
  /// consumption. Do not remove the staged file before its consumer finishes.
  static Future<List<PlatformFile>> paste() async {
    // Android clipboard URIs need the plugin's content resolver, not FileStat.
    if (!Platform.isAndroid && !Platform.isIOS) {
      final paths = await Pasteboard.files();
      if (paths.isNotEmpty) return fromPaths(paths);
    }
    final image = await Pasteboard.image;
    if (image == null || image.isEmpty) return const [];

    // Preserve encoded images. Windows supplies a BMP, which must be
    // converted before the composer can send it as image/png.
    final extension = switch (image) {
      [0x89, 0x50, 0x4e, 0x47, ...] => 'png',
      [0xff, 0xd8, 0xff, ...] => 'jpg',
      [0x47, 0x49, 0x46, 0x38, ...] => 'gif',
      [0x52, 0x49, 0x46, 0x46, _, _, _, _, 0x57, 0x45, 0x42, 0x50, ...] =>
        'webp',
      _ => null,
    };
    final bytes = extension == null ? await _toPng(image) : image;
    // The runtime reads paths asynchronously, including after the panel closes.
    // Stage raw clipboard images in a private OS temporary directory.
    final dir = await Directory.systemTemp.createTemp('zora_paste_');
    final name =
        'clipboard_${DateTime.now().millisecondsSinceEpoch}.${extension ?? 'png'}';
    final file = await File.fromUri(dir.uri.resolve(name)).writeAsBytes(bytes);
    return [PlatformFile(name: name, path: file.path, size: bytes.length)];
  }

  static Future<Uint8List> _toPng(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw const FormatException('Invalid clipboard image');
        }
        return Uint8List.sublistView(data);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}
