# SwiftUI Review

Run a focused SwiftUI review for this repository. Change code when asked; otherwise report findings with exact evidence.

## Step 0 — Sufficiency Check

1. Read the request and the affected views.
2. If the intended behavior is unclear but a safe scoped fix is possible, state the assumption in one line and proceed.
3. If a structural decision is genuinely blocked, ask at most three questions and stop.

## Steps

1. Inspect the affected view tree and its state owner. Identify the minimum files to touch.
2. Check state ownership:
   - `@State` only for view-owned value.
   - `@Observable` model owned by the screen with `@State`; bindings via `@Bindable` or `@Binding`.
   - Inputs passed in are `let` or `@Binding`, not copied once into `@State`.
   - No legacy `ObservableObject` unless the deployment floor forces it.
3. Check layout and accessibility:
   - Dynamic Type, 44pt targets, VoiceOver label/value/hint, Reduce Motion.
   - No fixed heights that clip text; test both light and dark schemes.
   - Use repo tokens or semantic colors. Do not add literal palette values where tokens exist.
4. Check performance:
   - No heavy computation in `body`.
   - Stable list identifiers; lazy containers for long lists.
   - Avoid `AnyView`; down-sample images; cancel async work with view lifetime.
5. Check UI-side concurrency boundaries. Hand off deeper task/actor issues to `SwiftConcurrency`.
6. Verify with the repo's build/test commands from `IOSSimulatorQA` when a Mac or xtool toolchain is available. Record the command and result. A code inspection alone is not runtime proof.
7. Report findings in severity order: Critical, High, Medium, Low. Include `path:line`, why it matters, the fix, and what was verified.

## Repo Notes

- The live dashboard is a safety-adjacent control surface. Show speed, battery, and fault state with unmistakable hierarchy.
- Experimental controls must remain labeled experimental; never make them look production-safe.
- Permission prompts for Location should appear only when a ride starts, not at first launch.

Scooter has no backend. Simulator checks prove build and UI states only; BLE and ride recording need a real scooter and dated device evidence.
