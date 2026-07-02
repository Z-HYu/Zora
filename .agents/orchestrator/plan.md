# Project Plan: Zora Flutter Desktop Hover Cursor Optimization

## Architecture / Overview
This project optimizes the desktop interaction experience for the `zora_flutter` application by adding `SystemMouseCursors.click` to interactive components (buttons, tabs, tree nodes, cards, voice input buttons).
- Target path: `apps/zora_flutter`
- Main tools required in worker/reviewer: `flutter analyze`, `flutter test` (if unit tests exist)

## Milestones

| # | Name | Scope | Dependencies | Status |
|---|------|-------|-------------|--------|
| 1 | Exploration & Target Identification | Identify all UI files and widgets that are interactive (sidebar, console, settings, voice input) and lack click pointer. | None | PLANNED |
| 2 | Implementation of Click Cursors | Wrap/update components in `apps/zora_flutter` to use `SystemMouseCursors.click`. | M1 | PLANNED |
| 3 | Verification & Analysis | Run static analysis (`flutter analyze`) and any tests to ensure clean compilation. | M2 | PLANNED |

## Interface Contracts & Changes
- Use `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` for custom gesture detector widgets.
- For buttons/InkWell, ensure hover cursors are default or explicitly set.
