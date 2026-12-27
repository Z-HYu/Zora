import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

IconData skillIcon(String id) => switch (id) {
  'zora-self-management' => LucideIcons.asterisk,
  'file-organizer' => LucideIcons.folder,
  'repo-reviewer' => LucideIcons.codeXml,
  'shell-ops' => LucideIcons.terminal,
  _ => LucideIcons.puzzle,
};
