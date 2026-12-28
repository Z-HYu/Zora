import 'package:flutter/widgets.dart';

part 'add_icon.dart';
part 'agent_icon.dart';
part 'approval_lock_icon.dart';
part 'archive_chat_icon.dart';
part 'attach_file_icon.dart';
part 'automation_icon.dart';
part 'camera_icon.dart';
part 'chat_icon.dart';
part 'chevron_down_icon.dart';
part 'close_icon.dart';
part 'code_review_icon.dart';
part 'copy_icon.dart';
part 'dark_mode_icon.dart';
part 'delete_chat_icon.dart';
part 'document_icon.dart';
part 'download_icon.dart';
part 'error_icon.dart';
part 'expand_preview_icon.dart';
part 'history_icon.dart';
part 'image_gallery_icon.dart';
part 'more_actions_icon.dart';
part 'pin_chat_icon.dart';
part 'plugins_icon.dart';
part 'refresh_icon.dart';
part 'rename_chat_icon.dart';
part 'search_icon.dart';
part 'send_message_icon.dart';
part 'settings_icon.dart';
part 'skills_icon.dart';
part 'success_check_icon.dart';
part 'terminal_icon.dart';
part 'warning_icon.dart';
part 'workspace_folder_filled_icon.dart';
part 'workspace_folder_icon.dart';

/// The four families of Zora icons, followed by the desktop rail variants.
enum ZoraIcons {
  // Navigation and workspace.
  workspace(_workspaceFolderPath),
  chat(_chatPath),
  search(_searchPath),
  plugins(_pluginsPath),
  skills(_skillsPath),
  automation(_automationPath),
  settings(_settingsPath),
  theme(_darkModePath),

  // Chat and attachments.
  add(_addPath),
  send(_sendMessagePath),
  image(_imageGalleryPath),
  camera(_cameraPath),
  attach(_attachFilePath),
  doc(_documentPath),
  copy(_copyPath),
  download(_downloadPath),

  // Agent and conversation actions.
  terminal(_terminalPath),
  code(_codeReviewPath),
  expand(_expandPreviewPath),
  lock(_approvalLockPath),
  pin(_pinChatPath),
  rename(_renameChatPath),
  more(_moreActionsPath, PaintingStyle.fill),
  archive(_archiveChatPath),

  // Status and feedback.
  checkCircle(_successCheckPath),
  warning(_warningPath),
  error(_errorPath),
  refresh(_refreshPath),
  clock(_historyPath),
  chevron(_chevronDownPath),
  delete(_deleteChatPath),
  close(_closePath),

  // Desktop rail.
  workspaceFilled(_workspaceFolderFilledPath, PaintingStyle.fill),
  agent(_agentPath);

  const ZoraIcons(this._buildPath, [this._style = PaintingStyle.stroke]);

  final Path Function() _buildPath;
  final PaintingStyle _style;
}

/// A scalable Zora vector icon that inherits [IconTheme] size and color.
class ZoraIcon extends StatelessWidget {
  const ZoraIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.strokeWidth = 1.8,
    this.semanticLabel,
  }) : assert(size == null || size >= 0),
       assert(strokeWidth > 0);

  final ZoraIcons icon;
  final double? size;
  final Color? color;

  /// Stroke in the 24-unit design grid. Filled icons ignore this value.
  final double strokeWidth;

  /// Leave null for decorative icons and controls with their own labels.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final dimension = size ?? theme.size!;
    final tint = color ?? theme.color!;
    final opacity = theme.opacity ?? 1;
    final glyph = Center(
      widthFactor: 1,
      heightFactor: 1,
      child: CustomPaint(
        size: Size.square(dimension),
        painter: _ZoraIconPainter(
          icon,
          opacity == 1 ? tint : tint.withValues(alpha: tint.a * opacity),
          strokeWidth,
        ),
      ),
    );
    return semanticLabel == null
        ? glyph
        : Semantics(label: semanticLabel, child: glyph);
  }
}

class _ZoraIconPainter extends CustomPainter {
  _ZoraIconPainter(this.icon, this.color, this.strokeWidth);

  final ZoraIcons icon;
  final Color color;
  final double strokeWidth;

  // Each glyph has one immutable outline, independent of theme and render size.
  static final _paths = <ZoraIcons, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final path = _paths.putIfAbsent(icon, icon._buildPath);
    final paint = Paint()
      ..color = color
      ..style = icon._style
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = strokeWidth;
    canvas
      ..save()
      ..translate((size.width - side) / 2, (size.height - side) / 2)
      ..scale(side / 24)
      ..drawPath(path, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_ZoraIconPainter oldDelegate) =>
      icon != oldDelegate.icon ||
      color != oldDelegate.color ||
      strokeWidth != oldDelegate.strokeWidth;
}

extension on Path {
  void circle(double x, double y, double radius) {
    addOval(Rect.fromCircle(center: Offset(x, y), radius: radius));
  }

  void arc(
    double x,
    double y,
    double radius, {
    bool largeArc = false,
    bool clockwise = true,
  }) {
    arcToPoint(
      Offset(x, y),
      radius: Radius.circular(radius),
      largeArc: largeArc,
      clockwise: clockwise,
    );
  }
}
