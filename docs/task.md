- `[x]` **1. Database Schema & Migration**
  - `[x]` Add Drizzle tables for `skills` and `skillActivations` in `core/zora_agent/src/database/schema.ts`.
  - `[x]` Add optional `skillId` column to `toolCalls` in `core/zora_agent/src/database/schema.ts`.
  - `[x]` Update `initDatabase()` in `core/zora_agent/src/database/db.ts` to create these tables.
  - `[x]` Add `try-catch` run migration statement in `db.ts` to alter `tool_calls` table and append `skill_id` column safely.
  - `[x]` Implement `skillRepository` operations inside `core/zora_agent/src/database/repository.ts`.

- `[x]` **2. Zora Skill Core Module (Registry & Matcher)**
  - `[x]` Create `core/zora_agent/src/skills/registry.ts` with local folder scanner, JSON parser, and toggle status methods.
  - `[x]` Create `core/zora_agent/src/skills/matcher.ts` with trigger-matching scoring logic.

- `[x]` **3. Agent Runtime Integration**
  - `[x]` Scan local directories on server startup in `core/zora_agent/src/index.ts`.
  - `[x]` Support WebSocket commands `skill.list` and `skill.toggle` inside `core/zora_agent/src/index.ts`.
  - `[x]` Call matcher in `executeRunFlow()`, persist skill activation, emit `skill.activated` event, and prepends `SKILL.md` instruction to LLM messages.
  - `[x]` Associate `skillId` during `addToolCall` inside `executeRunFlow()` and update activation status when run completes/fails.

- `[x]` **4. Flutter Client Integration**
  - `[x]` Add `fetchSkills()` and `toggleSkill()` in `apps/zora_flutter/lib/agent_client/agent_client.dart`.
  - `[x]` Handle `skill.list_response` event parsing inside `agent_client.dart`.

- `[x]` **5. Flutter Skills Page & Sidebar UI**
  - `[x]` Add "技能管理" to Left Sidebar in `apps/zora_flutter/lib/ui/app_shell.dart`.
  - `[x]` Create `SkillsWorkspace` page widget inside `apps/zora_flutter/lib/ui/pages/pages.dart` (or as a separate component).
  - `[x]` Support skill.activated event rendering in monospace timeline logs inside `apps/zora_flutter/lib/ui/widgets/run_timeline.dart`.

- `[x]` **6. Sample Skill Pack & Verification**
  - `[x]` Create built-in sample skill `skills/file-organizer/skill.json` and `SKILL.md`.
  - `[x]` Write unit test `core/zora_agent/test/skills.test.ts` and verify with `bun test`.
  - `[x]` Verify manually by compiling/running Flutter desktop app.

- `[x]` **6.6. Timeline Scroll Optimization (Reverse List)**
  - `[x]` Refactor `RunTimeline` in `apps/zora_flutter/lib/ui/widgets/run_timeline.dart` to use `ListView.builder(reverse: true)`.
  - `[x]` Invert the items parsing/layout index logic inside `itemBuilder` so that oldest events start from top and newest events append at bottom.
  - `[x]` Eliminate the need for legacy `jumpTo` and `animateTo` scrolling mechanisms on startup, letting Flutter's native bottom-anchor handle alignment.
  - `[x]` Run manual and automated verification to ensure reversed timeline scrolls smoothly.

- `[x]` **6.7. Upgrade Markdown Engine to `flutter_smooth_markdown`**
  - `[x]` Swap `flutter_markdown` dependency with `flutter_smooth_markdown` inside `apps/zora_flutter/pubspec.yaml`.
  - `[x]` Replace `MarkdownBody` with `SmoothMarkdown` and align the copyWith properties with the new naming conventions (`paragraphStyle`, `h1Style`, etc.) in `apps/zora_flutter/lib/ui/widgets/run_timeline.dart`.
  - `[x]` Refactor `widget_test.dart` assertions to target `SmoothMarkdown`.
  - `[x]` Verify that all widgets test compiling and running successfully.

- `[x]` **6.8. Integrate Material You (Dynamic Color) Theme**
  - `[x]` Add `dynamic_color: ^1.1.2` dependency to `apps/zora_flutter/pubspec.yaml`.
  - `[x]` Refactor `lightTheme` and `darkTheme` getters inside `apps/zora_flutter/lib/theme.dart` to support optional `dynamicScheme` mapping.
  - `[x]` Wrap the root `ShadApp` inside `DynamicColorBuilder` in `apps/zora_flutter/lib/main.dart` to resolve dynamic colors at runtime.
  - `[x]` Verify that all widgets test compiling and running successfully.

- `[x]` **6.9. Extract Dynamic Colors from Custom Uploaded Image**
  - `[x]` Add `file_picker: ^11.0.2` dependency to `apps/zora_flutter/pubspec.yaml`.
  - `[x]` Declare global ValueNotifiers in `apps/zora_flutter/lib/main.dart` to hold user selected image path and generated custom ColorSchemes.
  - `[x]` Integrate value listeners in the root `DynamicColorBuilder` of `main.dart` to prioritize custom extracted ColorScheme over system Material You scheme.
  - `[x]` Add the "Material You 动态主题取色" form group to general settings workspace inside `apps/zora_flutter/lib/ui/pages/pages.dart`, allowing image file picking and asynchronous M3 ColorScheme derivation via `ColorScheme.fromImageProvider`.
  - `[x]` Verify that all widgets test compiling and running successfully.

- `[x]` **6.10. Refactor Console Theme to Support Light Mode Adaptively**
  - `[x]` Update central console background color `termBg` inside `apps/zora_flutter/lib/ui/widgets/run_timeline.dart` to render `Color(0xFFF9FAFB)` in light mode, resolving visual split with outer shell.
  - `[x]` Adjust loading indicator and streaming status indicator contrast mapping (neutral gray, cyan tool state, and warm warning indicator colors) dynamically depending on theme brightness.
  - `[x]` Run widget tests to verify compilation and rendering behaviors.

- `[x]` **6.11. Implement Persistence for ThemeMode and Custom Image Theme**
  - `[x]` Add `shared_preferences: ^2.5.5` package to `apps/zora_flutter/pubspec.yaml`.
  - `[x]` Initialize SharedPreferences during startup in `apps/zora_flutter/lib/main.dart`.
  - `[x]` Attach change listeners to `themeModeNotifier` and `userSelectedImagePathNotifier` to automatically persist settings.
  - `[x]` Verify all widget tests run and compile successfully.

- `[x]` **6.12. Refactor All Hardcoded Accent Colors to Dynamic Theme Colors**
  - `[x]` Remove all remaining instances of hardcoded Indigo color constants (`Color(0xFF818CF8)` and `Color(0xFF4F46E5)`) inside `app_shell.dart` and `pages.dart`.
  - `[x]` Use `ShadTheme.of(context).colorScheme.primary` for sidebar selections, folder icons, "💎 升级 Plus" widgets, active AI model outlines, and welcome page decorations.
  - `[x]` Run widget tests to verify compilation and rendering behaviors.

- `[x]` **7. Phase 7: Desktop Automation MVP**
  - `[x]` Define cross-platform `AutomationAdapter` interface.
  - `[x]` Implement native macOS screen capture tool (`screencapture` execution wrapper or OS API) in Bun runtime sidecar.
  - `[x]` Implement Windows screen capture (PowerShell) and Linux `unsupported` stub.
  - `[x]` Register `screen.capture` tool inside `ToolRegistry` and configure its risk level in `PolicyEngine`.
  - `[x]` Support displaying captured screenshots inside Flutter run timeline process steps.
  - `[x]` Write automated tests for `screen.capture` tool in `core/zora_agent/test/automation.test.ts`.
  - `[ ]` Verify screen capture manually by running `run screen.capture` from the client.

- `[x]` **8. Phase 8: Remote command MVP (P3)**
  - `[x]` Device identity in `core/zora_agent/src/devices/`.
  - `[x]` 6-digit pairing + QR payload; phone types the code.
  - `[x]` HMAC-SHA256 CommandEnvelope (`run.create` unwraps to a remote run).
  - `[x]` In-process WebSocket relay (no separate Relay process).
  - `[x]` Remote runs bump medium+ tools to approval; events broadcast to all clients.
  - `[x]` E2E encryption, signing keys, kill switch (P4).

- `[x]` **11. Phase 11: Security hardening (P4)**
  - `[x]` CommandEnvelope v2 Ed25519 + AES-GCM ciphertext (HMAC v1 still accepted).
  - `[x]` Relay/logs see metadata + ciphertext only.
  - `[x]` Tool timeout + global kill switch with persist.
  - `[x]` Allowlist/denylist, injection hints, audit export, sensitive redaction.
  - `[x]` Settings → 安全 tab.
