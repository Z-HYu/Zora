# Zora Flutter Architecture Rules & Agent Guidelines

This rule set defines the architectural boundaries and coding constraints for the Zora Flutter client, acting as a project-scoped guidance file loaded automatically by Antigravity agents.

For implementation, refactoring, API documentation, and review, use [zora-code-style](skills/zora-code-style/SKILL.md). Write new or updated code comments and API documentation in Chinese.

For bug fixes, regressions, and proposed fixes from review findings, use [zora-root-cause-fix](skills/zora-root-cause-fix/SKILL.md) to verify the real user path and evaluate the originating design before choosing where to change code.

---

## 1. One-Sentence Principle
> **Flutter is ONLY responsible for UI rendering, user interaction, and state presentation.** 
> All Agent orchestrations, tool execution (file/shell/browser), policy judgements, and credential management MUST happen in the Bun/TS Agent Runtime or Native Kernel.

---

## 2. Layered Architecture (MVVM + Repository)
All feature extensions must strictly adhere to the following uni-directional dependency layer:
```text
View -> ViewModel -> Repository -> AgentClient / Service
```
- **View**: Renders UI and forwards user actions to the ViewModel.
- **ViewModel / Provider**: New application state uses generated Riverpod `@riverpod` providers and Notifiers. Long-lived application dependencies use `@Riverpod(keepAlive: true)`; during R0 existing ChangeNotifier remains the single writer behind the root container. No Flutter widgets in business state. Run code generation and riverpod_lint before merging.
- **Repository**: Isolates `AgentClient` (WebSocket) commands, mapping WebSocket payloads into domain/feature-specific models and streams.
- **AgentClient**: Manages the low-level connection handshake, WebSocket frame streaming, and event parsing.

*Strictly Prohibited*:
- Views/Widgets directly managing WebSocket streams or subscribing to `AgentClient` event loops.
- Core layers (`AgentClient`, `Repository`) holding `BuildContext` or importing Flutter UI widgets.

---

## 3. Directory Layout Guidelines
Code is structured by **feature-first** namespaces. Avoid monolithic files.
```text
lib/
  main.dart
  agent_client/
    agent_client.dart
    event_reducer.dart
  ui/
    app_shell.dart
    theme/             # Global Material You & Shadcn theme tokens
    widgets/           # Stateless reusable widgets (StatusBadge, RiskBadge)
  features/            # Domain-isolated MVVM structures
    runs/
    approvals/
    settings/
    skills/
```
- If a widget depends on domain IDs (`runId`, `approvalId`), place it inside `features/<feature>/widgets/` rather than global `ui/widgets/`.

---

## 4. Event Reducer Specification
- All incoming `ZoraEvent` streams must flow through the central `EventReducer` to ensure deduplication (by `eventId`), sequence gap detection, sequence sorting, and incremental compilation of output `delta` strings.
- Never write page-level switch listeners that bypass the central Reducer.

---

## 5. Strict Coding Prohibitions (Never Violate)
1. **No Agent Loop in Flutter**: Never build agent control flow loops, prompt generators, or model routers inside Flutter.
2. **No Direct Tool Execution**: Views/Repositories must not trigger terminal scripts, browser commands, or file system modifications directly. These are dispatched as command payloads to Agent Runtime.
3. **No Direct WebSocket Reference in Views**: Views must only observe ViewModels.
4. **No Giant Files**: Never write/expand monolithic aggregation files (e.g. `pages.dart`). Keep classes highly decoupled.
5. **No Local Secrets**: Never save API keys, authorization tokens, or encryption secrets in the UI.

---

## 6. Testing Requirements
For any added or modified feature namespace, you must supply matching tests under:
```text
test/features/<feature>/<feature>_view_model_test.dart
test/features/<feature>/<feature>_repository_test.dart
```

---

## 7. Naming Conventions
- Dart Files: `snake_case.dart` (Avoid vague titles like `common.dart`, `helpers.dart`, `utils.dart`).
- Class Names: `UpperCamelCase`.
- Variables & Methods: `lowerCamelCase`.
