---
name: IOSSimulatorQA
description: Build, launch, and verify iOS apps in Simulator or an xtool path with screenshots, logs, accessibility, and evidence. USE WHEN verify UI, simulator test, build app, launch crash, screenshot, TestFlight preflight, or UI regression. NOT FOR App Store metadata (use AppStoreRelease) or unit-test design alone (use SwiftTesting).
---

# IOSSimulatorQA

A build and Simulator verification skill for Scooter Remote.

## Voice Notification

**When executing a workflow, do BOTH:**

1. **Send voice notification**:
   ```bash
   curl -s -X POST http://localhost:31337/notify \
     -H "Content-Type: application/json" \
     -d '{"message": "Running WORKFLOWNAME in IOSSimulatorQA"}' \
     > /dev/null 2>&1 &
   ```
2. **Output text notification**:
   ```
   Running **WorkflowName** in **IOSSimulatorQA**...
   ```

The notification endpoint is optional outside LifeOS; a failed connection must not block the work.


## Workflow Routing

| Workflow | Trigger | File |
|----------|---------|------|
| **Verify** | "verify in simulator", "build app", "launch crash", "screenshot", "TestFlight preflight" | `Workflows/Verify.md` |

## Repo Ground Truth

- Unsigned simulator build:
  ```bash
  xcodegen generate
  xcodebuild build -project Scooter.xcodeproj -scheme Scooter -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet
  ```
- Check the debug panel and all disabled/unavailable states without a scooter connected.
- Device-only checks: scan filter `FF60`, connect, live speed/battery/fault, lock/unlock, light/gear/speed limit, auto-reconnect, and ride map permission flow.

## Gotchas

- A generic Simulator build does not prove a specific runtime flow. Boot a concrete device and exercise the changed screen.
- Homebrew's rsync can shadow `/usr/bin/rsync` and break Xcode copy phases. Keep `/usr/bin` first in PATH.
- `Config.swift` and signing identity files are gitignored. Never commit them or paste their contents into logs.
- A Simulator cannot prove BLE, HealthKit device data, Sign in with Apple production, or real push behavior. Mark those as device-only checks.
- Do not report a build success from a command that was not executed.

## Examples

**Example 1: crash on launch**
```
User: "The app crashes when I open Settings"
-> Reproduces on a booted simulator and captures the log
-> Fixes the fault and relaunches
-> Saves a screenshot and exact command output
```

**Example 2: release preflight**
```
User: "Check this build before TestFlight"
-> Runs unit tests, unsigned build, launch smoke, key screens
-> Lists device-only checks that remain
-> Reports PASS/BLOCKED per check
```

## Sources

- [conorluddy/ios-simulator-skill](https://github.com/conorluddy/ios-simulator-skill)
- [Apple Xcode external-agent access](https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode)
