# Scooter iOS: Dashboard Redesign and Test Suite

Date: 2026-12-28
Status: Active
Branch: feat/dashboard-and-tests

## Problem

The Scooter app works but looks unfinished on TestFlight:

- Telemetry is rendered as plain `List` text rows with ad hoc spacing and colors.
- Status values (battery, faults, recording) have no visual hierarchy.
- No unit tests exist for the Voltix protocol or trip models.
- PR CI builds the app but never runs tests.

## Scope

### In scope

1. Design tokens in `Scooter/ScooterTheme.swift` (spacing, radius, palette, battery thresholds).
2. `Scooter/DashboardView.swift`: hero speed readout (km/h + mph), battery bar, fault banner, status chips, metric tiles, serial row, relative update time.
3. `Scooter/ContentView.swift`: switch to `NavigationStack`, embed `DashboardView`, accessible status badges, refresh button, remove manual spacer hacking in the notes section.
4. `ScooterTests` target wired in `project.yml` and the `Scooter` scheme.
5. Unit tests for protocol framing, telemetry decoding, unlock validation, candidate safety, identity hints, and trip models.
6. CI runs `xcodebuild test` on an available iPhone simulator in the PR job.

### Out of scope

- No changes to BLE frame formats or command candidates.
- No new features beyond a dashboard refresh action.
- No App Store metadata or privacy changes.

## Acceptance

- [x] `xcodebuild build` succeeds for generic iOS.
- [x] `xcodebuild build-for-testing` compiles the test bundle for generic iOS Simulator.
- [ ] PR CI runs `ScooterTests` on a simulator and passes.
- [ ] Dashboard renders on device/simulator without clipped or overlapping text.

## Risks

- Protocol tests encode existing wire behavior; they will fail loudly if the parser changes.
- Simulator destination chosen dynamically in CI; a runner with no iPhone runtime fails the step.
