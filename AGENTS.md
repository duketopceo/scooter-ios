# AGENTS.md — scooter-ios

Native SwiftUI and CoreBluetooth client for the HopCycle W3 Max. Inherits from `duketopceo/luke-agents`; this file specializes.

[ROADMAP.md](ROADMAP.md) defines 100% completion and the `Revenue-ready gate`. Overall completion requires every product item and gate row to be Done; individual rows can close independently as evidence lands.

## Guardrails

- Keep unsafe BLE commands unimplemented: unbind `0x42`, disabled-reset `0x43`, and OTA `0x91–0x93`.
- Core connection, telemetry, light, and ride logging work offline. A paywall or experiment must not block safety or live telemetry.
- Monetization stays local unless a server is explicitly designed: paid download or StoreKit unlock needs purchase, restore, refund, and offline entitlement tests.
- Telemetry never stores scooter serial, BLE frames, ride GPS, or battery history without explicit consent and retention rules. Crash reports exclude location and identifiers.
- Link PR, build, StoreKit test, hardware record, dashboard, or command evidence when closing a gate row. Compile-only or simulator-only evidence never verifies BLE behavior.
