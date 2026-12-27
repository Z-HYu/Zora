import 'package:zora_flutter/l10n/l10n.dart';
import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:flutter/widgets.dart';
import 'package:json_patch/json_patch.dart';

/// Applies a complete AG-UI activity atomically, retaining the previous value on error.
Map<String, dynamic> toolActivity(
  String id,
  Map payload,
  Map<String, dynamic>? previous,
) {
  if (payload['activity_type'] != 'a2ui-surface') {
    throw const FormatException('Unsupported activity');
  }
  dynamic content = payload['content'];
  if (payload['patch'] case final List patch) {
    if (previous == null || patch.isEmpty) {
      throw const FormatException('Missing surface');
    }
    for (final op in patch) {
      if (op['op'] != 'replace' ||
          !const {
            '/a2ui_operations/0/createSurface/dataModel/tool/status',
            '/a2ui_operations/0/createSurface/dataModel/tool/name',
          }.contains(op['path']) ||
          op['value'] is! String) {
        throw const FormatException('Invalid tool patch');
      }
    }
    content = JsonPatch.apply(previous, patch.cast<Map<String, dynamic>>());
  }
  final message = (content['a2ui_operations'] as List).single;
  final surface = message['createSurface'] as Map;
  if (message['version'] != '1.0' ||
      surface['surfaceId'] != id ||
      surface['catalogId'] != BasicCatalog.v1_0Id ||
      (surface['components'] as List).any(
        (item) => !const {'Text', 'Column', 'Card'}.contains(item['component']),
      )) {
    throw const FormatException('Invalid tool surface');
  }
  return Map<String, dynamic>.from(content as Map);
}

/// Renders only the local basic catalog. Historical cards never dispatch actions.
class ToolSurface extends StatefulWidget {
  const ToolSurface({super.key, required this.content});
  final Map<String, dynamic> content;

  @override
  State<ToolSurface> createState() => _ToolSurfaceState();
}

class _ToolSurfaceState extends State<ToolSurface> {
  final _processor = MessageProcessor<ComponentImplementation>(
    catalogs: [basicCatalog()],
  );
  SurfaceModel<ComponentImplementation>? _surface;

  @override
  void initState() {
    super.initState();
    _processor.model.onSurfaceCreated.subscribe(
      (surface) => _surface = surface,
    );
    _processor.processMessages(
      (widget.content['a2ui_operations'] as List).cast<Map<String, dynamic>>(),
    );
  }

  @override
  void didUpdateWidget(ToolSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next =
        (widget.content['a2ui_operations'] as List).single['createSurface'];
    final old =
        (oldWidget.content['a2ui_operations'] as List).single['createSurface'];
    final tool = next['dataModel']['tool'];
    final previous = old['dataModel']['tool'];
    if (tool['status'] != previous['status'] ||
        tool['name'] != previous['name']) {
      _processor.processMessages([
        {
          'version': '1.0',
          'updateDataModel': {
            'surfaceId': next['surfaceId'],
            'path': '/tool',
            'value': tool,
          },
        },
      ]);
    }
  }

  @override
  void dispose() {
    _processor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = _surface;
    return surface == null
        ? Text(context.l10n.runToolStatusUnavailable)
        : A2uiSurface(surface: surface);
  }
}
