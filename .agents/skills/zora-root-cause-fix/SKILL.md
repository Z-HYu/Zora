---
name: zora-root-cause-fix
description: Use when investigating or fixing Zora bugs, regressions, failing tests, or review findings. Verify whether real user actions or system events can trigger the failure, trace the first broken assumption, and evaluate the originating design before patching a symptom.
---

# Fix the cause in the real workflow

## Establish reachability

- Start with the user's goal, initial state, entry point, actions in order, expected outcome, and observed failure. Include relevant system events such as a disconnect, background completion, restart, or delayed response.
- Walk the actual production path. Check what the UI enables, which handler runs, what it sends, and which state transitions or permissions allow the next step. Consider other supported entry points when a UI guard blocks one route.
- Distinguish a reproduced failure, a path supported by code evidence, and an unverified hypothesis. A test that calls a helper directly or injects an impossible event order establishes only what happens under those inputs. If a path appears unreachable, identify the blocking condition and check whether the test represents a real contract. Avoid changing production behavior just to accommodate a fabricated state.
- Keep a defensive test when a public boundary must reject invalid input even if the current UI cannot produce it. If evidence is incomplete, name the missing observation and test the hypothesis before ruling it out.

## Locate the first wrong decision

Trace the symptom backward through the relevant boundaries. Compare the failing path with a working one and identify the earliest point where the system violates the intended behavior. Name the component that owns that decision and the evidence linking it to the symptom.

Question the original design. Does the operation make sense for the user's goal? Should it be offered in this state? Is the state owned by the right layer? Can a redundant operation, conflicting source of truth, or invalid transition be removed? If the upstream contract is sound, find the first consumer that breaks it.

Choose the smallest change that restores the intended behavior across affected callers. Preserve independent safety checks. Avoid hiding the symptom with a delay, retry, swallowed error, UI filter, or duplicate state. If the source is outside the authorized scope, describe any necessary containment as temporary and identify the remaining cause.

## Verify the original outcome

Reproduce the failure before changing code when feasible. Exercise the real entry point or a faithful test of its contract. Verify the user's final outcome, relevant side effects, and a neighboring valid path. Report the trigger, cause, chosen fix, verification, and any remaining uncertainty concisely.

For example, if reconnecting shows a duplicate message, trace one send through dispatch, Runtime persistence, replay, and rendering. Two Run IDs may indicate duplicate submission. One event ID delivered twice may be normal replay overlap. Check which occurred before changing the timeline. Filtering equal text would also hide two intentional sends.
