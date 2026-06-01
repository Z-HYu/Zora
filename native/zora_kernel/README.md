# Zora Native Kernel

This directory is reserved for the thin native layer that backs Zora's platform-specific capabilities.

The Bun/TypeScript agent runtime owns orchestration. Native Kernel code should stay focused on:

- OS automation adapters.
- Platform permissions.
- Local inference bindings.
- Cryptography and signing helpers when native APIs are required.
- Hard safety boundaries that should not live in the agent planner.

Do not put agent planning, skill orchestration, model routing, or UI event reduction here.
