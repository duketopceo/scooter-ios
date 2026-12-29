# Swift Concurrency Review

Audit one concurrency boundary at a time. Prefer proof from the compiler and tests over speculation.

## Step 0 — Sufficiency Check

1. Read the affected types and the call site.
2. If the ownership boundary is unclear, trace who creates, mutates, and consumes the state before proposing a fix.
3. Ask only if a product-level behavior choice blocks the fix.

## Steps

1. Identify the isolation boundary: main actor, custom actor, serial queue, or unisolated.
2. Trace mutable state across that boundary. List every writer and reader.
3. Check these failure modes:
   - Main-actor mutation from a nonisolated callback.
   - Unstructured `Task` with no cancellation or owner.
   - Detached tasks used for convenience.
   - Continuations resumed zero times or twice.
   - Blocking work on the main actor, including file I/O, decoding, or locks.
   - Retained self in long-lived tasks and streams.
   - `@unchecked Sendable` without a documented invariant.
4. Prefer structured concurrency and explicit cancellation. Use an actor for mutable shared state, a Sendable value snapshot for UI, and `.task` for view lifetime.
5. Check Swift language mode and iOS floor from the repo. Do not introduce newer-only APIs.
6. Run the repo's compiler/test command. Capture warnings as evidence, not as an excuse to suppress them.
7. Report severity, `path:line`, ownership trace, fix, and verification result.

## Repo Notes

- CoreBluetooth delegates deliver on the queue you choose. Keep `ScooterBLE` state on a serial queue or actor and publish immutable snapshots to the main actor.
- Reconnect, scan filtering, and write/ack sequencing must stay serialized. Do not start a second scan while a connection is pending.
- App supports iOS 16 and Swift 5 language mode; avoid Swift 6-only API or concurrency assumptions that break that floor.
- Trip recording, location, and BLE writes cross boundaries; stop recording on disconnect without fabricating missing track points.

Scooter has no backend. Simulator checks prove build and UI states only; BLE and ride recording need a real scooter and dated device evidence.
