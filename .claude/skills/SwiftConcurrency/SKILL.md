---
name: SwiftConcurrency
description: Review Swift concurrency, actor isolation, Sendable boundaries, and task lifetimes. USE WHEN async/await, actor, @MainActor, Sendable, cancellation, Swift 6 migration, timers, streams, or concurrency warning. NOT FOR SwiftUI layout (use SwiftUIPro) or test-only work (use SwiftTesting).
---

# SwiftConcurrency

A concurrency review skill for Scooter Remote.

## Voice Notification

**When executing a workflow, do BOTH:**

1. **Send voice notification**:
   ```bash
   curl -s -X POST http://localhost:31337/notify \
     -H "Content-Type: application/json" \
     -d '{"message": "Running WORKFLOWNAME in SwiftConcurrency"}' \
     > /dev/null 2>&1 &
   ```
2. **Output text notification**:
   ```
   Running **WorkflowName** in **SwiftConcurrency**...
   ```

The notification endpoint is optional outside LifeOS; a failed connection must not block the work.


## Workflow Routing

| Workflow | Trigger | File |
|----------|---------|------|
| **Review** | "review concurrency", "data race", "actor", "Sendable", "Task", "async bug" | `Workflows/Review.md` |

## Repo Ground Truth

- CoreBluetooth delegates deliver on the queue you choose. Keep `ScooterBLE` state on a serial queue or actor and publish immutable snapshots to the main actor.
- Reconnect, scan filtering, and write/ack sequencing must stay serialized. Do not start a second scan while a connection is pending.
- App supports iOS 16 and Swift 5 language mode; avoid Swift 6-only API or concurrency assumptions that break that floor.
- Trip recording, location, and BLE writes cross boundaries; stop recording on disconnect without fabricating missing track points.

## Gotchas

- A `@MainActor` view model mutated from a background callback is still a bug; isolation must be visible at the mutation site, not inferred.
- `Task { }` in a view body or init can outlive the view. Prefer `.task` for view-lifetime work and store long-lived tasks explicitly.
- `@unchecked Sendable` is a suppression, not a fix. If it is unavoidable, document the lock or queue that guarantees safety.
- Continuations must resume exactly once on every path, including cancellation and error.
- Do not raise the deployment floor or Swift language mode to make a warning disappear.

## Examples

**Example 1: delegate callback warning**
```
User: "Fix the Swift 6 warnings in the BLE controller"
-> Maps which queue owns mutable state
-> Isolates the state and publishes a Sendable snapshot
-> Re-runs the build to confirm warnings are gone
```

**Example 2: leaked task**
```
User: "The screen keeps updating after it closes"
-> Finds the unstructured Task and its owner
-> Moves lifetime to .task or cancels it on disappear
-> Verifies with a test or targeted run
```

## Sources

- [AvdLee/Swift-Concurrency-Agent-Skill](https://github.com/AvdLee/Swift-Concurrency-Agent-Skill)
- [twostraws/Swift-Agent-Skills directory](https://github.com/twostraws/Swift-Agent-Skills)
