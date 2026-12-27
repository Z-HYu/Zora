---
name: zora-code-style
description: Apply Zora repository coding conventions and English API contract documentation when implementing, refactoring, documenting, or reviewing Zora source, especially Flutter/Dart, Riverpod state, transport, protocol, and feature boundaries.
---

# Zora Code Style and Architecture Contracts

This repository-scoped engineering Skill applies to source and tests. It is not a product Runtime Skill; do not install it into the product's `skills/` tree. Review `.agents/AGENTS.md`, `docs/flutter-architecture-rules.md`, `docs/event-protocol.md`, and `docs/state-management-refactor.md` for relevant boundaries and actual migration stages.

## Code style

- All new or updated source comments, API documentation, technical identifiers, and engineering Skill instructions use English. Preserve localized UI strings and unrelated existing comments.
- Use lowercase `kebab-case` for new or renamed TypeScript and JavaScript source and test files. Separate words with a single hyphen and preserve suffixes such as `.test.ts` and `.d.ts`. Use `agent-loop.ts`, `task-router.ts`, and `agent-loop.test.ts`. When renaming a file, update all imports, re-exports, and other path references.
- Dart files use `snake_case.dart`; classes/enums/typedefs use `UpperCamelCase`; methods/fields/variables use `lowerCamelCase`. Prefer domain names over generic catch-all files.
- Use feature-first layout: shared UI in `ui/`, feature-specific widgets/state under `features/<feature>/`, composition in `app/`, and transport under `agent_client/`. Avoid giant aggregation files.
- Prefer typed immutable domain values, explicit constructor dependencies, stable keys, and immutable state snapshots. Decode DTOs at boundaries. Do not expose mutable collections as provider state.
- Follow surrounding TypeScript and Rust conventions. Keep command/event schemas synchronized with consumers. Use JSDoc/TSDoc or rustdoc for exported contracts, including ownership, units, errors, and side effects.
- Regenerate generated files; never manually edit `*.g.dart`, generated Rust bindings, or vendored sources solely to reformat them.

## English API documentation

Documentation is part of the architecture contract. For each new or changed public abstract interface, provide a class-level `///` contract and document every public method and property, including stream getters. Use resolvable Dartdoc references such as `[ZoraEvent]`, `[connect]`, and `[runId]`, with backticks for wire literals.

Cover applicable details:
1. **Responsibility and boundary:** what the interface owns and what belongs elsewhere.
2. **Lifecycle:** creator/owner, initialization order, subscription responsibility, disposal, invalid use after disposal.
3. **Parameters:** meaning, defaults, units, valid values, identity/scope constraints.
4. **Async/return semantics:** separate dispatch, acceptance, confirmation, persistence, completion; identify the actual confirming event.
5. **Side effects and failures:** state changes, I/O, exceptions, disconnects, rejected commands, unknown results and missing acknowledgments.
6. **Concurrency and retry:** idempotency, duplicate effects, cancellation/generation, reconciliation instead of unsafe retries.
7. **Streams:** broadcast, initial value, pre-subscription delivery, order, duplicates, replay marker/boundary, closing.

Interfaces, repositories, protocol fields, and operations with side effects merit detailed docs. Notifiers describe state ownership/transitions; Providers describe dependency scope, retention, and disposal; implementation comments explain why or extra constraints. Do not mechanically repeat names, duplicate the entire interface on overrides, or document planned behavior as implemented. Verify the source, protocol handler, and tests.

Example:

```dart
/// Requests a pause of the run identified by [runId].
///
/// The Runtime validates the transition; confirm the outcome from status
/// events. The void return does not acknowledge execution. Do not blindly
/// retry an uncertain command.
void pauseRun(String runId);
```

Current `createRun` boolean reports local dispatch, not Runtime acceptance or completion. Paired dispatch does not forward local Skill selection; legacy replay has no completion acknowledgment. Do not claim planned Replay V2 guarantees or silently modify behavior in documentation-only changes.

## Architecture and Riverpod

- Flutter renders and forwards explicit commands. The Runtime/native layer owns agent execution, tooling, policy, model routing, and authorization.
- View → Provider/Notifier/ViewModel → Repository → transport; data/business layers do not hold BuildContext or widgets. Widgets do not create sockets, directly subscribe to Runtime events, execute tools, or hold credentials. Use a single event reduction path.
- Use generated `@riverpod` for new providers and `@Riverpod(keepAlive: true)` for application-owned resources. Derived short-lived providers/families default to autoDispose. Retain a single root container with injected dependencies; subscribe before connect and cancel subscriptions before closing transport. Do not tie Runtime connection or run lifecycle to page/route visibility.
- R0 keeps `LegacyRunBinding` as a DI handle for the existing single-writer ViewModel and Listenable notifications. Do not directly return a ChangeNotifier as generated provider state, duplicate the reducer, or use manual legacy providers as a permanent alternative.
- Use `ref.watch/select` for values rendered, `ref.read` for explicit actions, and `ref.listen` for one-shot UI effects. Don't watch an entire snapshot from the app shell. Local focus, inputs, scrolling, and animations remain local. Actual widget builds and provider notifications are separate metrics.
- Runtime confirmed state is authoritative; keep pending operations separate. Preserve stable run/item identities, scope/generation isolation, delta ordering, and approval semantics. Never treat socket writes, timeout, or non-empty history as confirmation. Reconcile unknown results before retrying a non-idempotent command.

## Verification

Review the smallest necessary changes. In `apps/zora_flutter` use Flutter's bundled Dart, matching the committed constraints and lockfile:
```sh
flutter pub get
dart run build_runner build
dart format <changed-dart-files>
dart analyze
flutter test --no-pub
```
Do not disable riverpod_lint across the app. Independent non-Riverpod packages have their own analyzer context. Test changed contracts with fake transport and independent ProviderContainers, including first events, disposal, failed startup, and command forwarding. For Runtime changes use targeted `bun test` or `make test-agent`; for Rust use Cargo format/check/test in the affected crate. Run relevant checks; documentation changes may use narrower checks. Never claim a test passed without observed results. Check `git diff --check`, staged files, lock and generated output. Report skipped tests, existing analyzer infos and platform limits distinctly.

This Skill does not authorize cloud-to-local work, pushing, publishing, credential access, or production mutations beyond the user's task.
