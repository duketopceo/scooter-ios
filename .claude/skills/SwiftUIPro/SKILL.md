---
name: SwiftUIPro
description: Review and fix SwiftUI code with modern state ownership, accessibility, layout, and performance checks. USE WHEN SwiftUI, view refactor, @Observable, @State, layout, animation, accessibility, or UI bug. NOT FOR concurrency-only work (use SwiftConcurrency) or App Store metadata (use AppStoreRelease).
---

# SwiftUIPro

A review skill for Scooter Remote. tailored for Scooter's live BLE dashboard and experimental-control labels.

## Voice Notification

**When executing a workflow, do BOTH:**

1. **Send voice notification**:
   ```bash
   curl -s -X POST http://localhost:31337/notify \
     -H "Content-Type: application/json" \
     -d '{"message": "Running WORKFLOWNAME in SwiftUIPro"}' \
     > /dev/null 2>&1 &
   ```
2. **Output text notification**:
   ```
   Running **WorkflowName** in **SwiftUIPro**...
   ```

The notification endpoint is optional outside LifeOS; a failed connection must not block the work.


## Workflow Routing

| Workflow | Trigger | File |
|----------|---------|------|
| **Review** | "review SwiftUI", "fix this view", "UI bug", "accessibility" | `Workflows/Review.md` |

## Repo Ground Truth

- The live dashboard is a safety-adjacent control surface. Show speed, battery, and fault state with unmistakable hierarchy.
- Experimental controls must remain labeled experimental; never make them look production-safe.
- Permission prompts for Location should appear only when a ride starts, not at first launch.

## Gotchas

- Do not introduce a new architecture for a view fix. Follow the repo's existing state model.
- `@State` initialized from an input value does not refresh when the input changes; use `let`, `@Binding`, or an explicit id.
- Do not put network calls, formatters, sorting, or image decoding in `body`.
- Tap targets below 44pt and low-contrast custom colors are review defects, not polish.
- If a change touches platform availability, re-read the repo's actual iOS floor; these apps differ from iOS 16 to iOS 26.

## Examples

**Example 1: dark-mode contrast bug**
```
User: "Fix unreadable ink on the dark cards"
-> Runs Review on the affected views and tokens
-> Checks both color schemes and screenshot evidence
-> Reports exact files and verification output
```

**Example 2: slow list**
```
User: "The library list stutters while typing"
-> Inspects body work, identifiers, and lazy containers
-> Moves filtering or decoding out of the render path
-> Verifies with a focused test or simulator run
```

## Sources

- [twostraws/SwiftUI-Agent-Skill](https://github.com/twostraws/SwiftUI-Agent-Skill)
- [AvdLee/SwiftUI-Agent-Skill](https://github.com/AvdLee/SwiftUI-Agent-Skill)
- [Dimillian/Skills](https://github.com/Dimillian/Skills)
