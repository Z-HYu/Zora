part of 'zora_icon.dart';

Path _copyPath() => Path()
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(9, 9, 13, 13),
      const Radius.circular(2),
    ),
  )
  ..moveTo(5, 15)
  ..lineTo(4, 15)
  ..arc(2, 13, 2)
  ..lineTo(2, 4)
  ..arc(4, 2, 2)
  ..lineTo(13, 2)
  ..arc(15, 4, 2)
  ..lineTo(15, 5);
