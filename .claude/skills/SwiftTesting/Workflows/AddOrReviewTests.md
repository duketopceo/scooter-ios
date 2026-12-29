# Add or Review Tests

Write tests that fail for the real bug and pass only when behavior is correct.

## Step 0 — Sufficiency Check

1. Read the behavior change, existing test target, and test command.
2. If no test target exists, add one only when the change justifies it, or state why verification is blocked.
3. Do not ask the user to restate acceptance criteria that are already in the request or repo docs.

## Steps

1. State the behavior to prove and the smallest seam that exposes it.
2. Choose the framework:
   - Swift Testing for new unit tests when the repo supports it.
   - XCTest for XCUITest, UI automation, or targets that already require it.
3. Make the test deterministic:
   - Inject clocks, UUIDs, transport, and timers.
   - No real network, no live API keys, no sleeping.
   - Await async work; use `@MainActor` when the code under test is isolated.
4. Cover the bug's boundary cases: empty, malformed, stale, unauthorized, retry, cancellation, or off-by-one as relevant.
5. Confirm the test fails without the fix when reproducing a bug, then passes with it.
6. Run the narrow test first, then the repo's full relevant suite.
7. Report command, pass/fail counts, and any untested hardware-only path.

## Repo Notes

- The repo currently has no unit-test target in `Package.swift`. Add tests before changing BLE frame encoding, decode, or trip math.
- `xcodegen generate` plus an unsigned simulator build is the current CI check.
- BLE, lock/unlock, and ride recording cannot be verified in the simulator. Require dated device evidence for those paths.

Scooter has no backend. Simulator checks prove build and UI states only; BLE and ride recording need a real scooter and dated device evidence.
