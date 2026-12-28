part of 'zora_icon.dart';

Path _imageGalleryPath() => Path()
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(3, 4, 18, 16),
      const Radius.circular(2.5),
    ),
  )
  ..circle(8.5, 9.5, 1.5)
  ..moveTo(21, 15)
  ..lineTo(16.5, 10.5)
  ..arc(14.38, 10.5, 1.5, clockwise: false)
  ..lineTo(6, 19);
