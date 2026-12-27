# Zora Native Kernel

This directory contains the `zora_core` Rust crate. Its current Flutter API exposes the library version through [src/api.rs](src/api.rs). The crate name and the Dart loader stem stay aligned across platforms.

Run these commands from the repository root.

```sh
make test-rust
make build-rust
make generate
```

Install Rust and the platform toolchain to build the library. For binding generation, install `flutter_rust_bridge_codegen` at the version pinned in [Cargo.toml](Cargo.toml). The generator reads [client/flutter_rust_bridge.yaml](../client/flutter_rust_bridge.yaml) and writes `native/src/frb_generated.rs` and `client/lib/src/rust/`.

The Flutter plugin uses `client/rust_builder/zora_core_link` to locate this crate through the platform plugin directories. The link points to `../../native`. Run `pnpm link:core` to recreate it. On Windows, [scripts/dev.ps1](../scripts/dev.ps1) prepares a directory junction before launching Flutter.

The Bun/TypeScript agent runtime owns orchestration. Native Kernel code should stay focused on:

- OS automation adapters.
- Platform permissions.
- Local inference bindings.
- Cryptography and signing helpers when native APIs are required.
- Hard safety boundaries that should not live in the agent planner.

Do not put agent planning, skill orchestration, model routing, or UI event reduction here.
