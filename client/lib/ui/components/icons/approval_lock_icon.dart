part of 'zora_icon.dart';

Path _approvalLockPath() => Path()
  ..moveTo(12, 15)
  ..lineTo(12, 17)
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTRB(4, 11, 20, 21),
      const Radius.circular(2),
    ),
  )
  ..moveTo(16, 11)
  ..lineTo(16, 7)
  ..arc(8, 7, 4, clockwise: false)
  ..lineTo(8, 11)
  ..close();
