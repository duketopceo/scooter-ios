# Scooter roadmap

Living board for **Scooter Remote** (iPhone/iPad). Protocol and hardware truth: [README.md](README.md). Release truth: [RELEASE_NOTES.md](RELEASE_NOTES.md).

**v1 in one line:** Native, no-account Bluetooth remote for the HopCycle W3 Max with live telemetry, ride logs, battery history, and verified controls.

| Surface | Status | Truth |
|---|---|---|
| Live behavior | Partial | Stationary telemetry and light verified; moving speed/current and full charge inference still need hardware proof |
| TestFlight | Active | **1.0.5**; CI builds PRs and uploads on `ios-v*` tags or manual dispatch |
| App Store | Open | Not submitted |
| Revenue-ready | Open | No paid app, unlock, or purchase path; see gate below |

Update this file when a gate lands. Prefer hardware records, builds, and commands over adjectives.

---

## Product completion gate

100% also requires these product rows to be Done before the revenue gate can close.

| Item | Done when | Status | Evidence |
|---|---|---|---|
| Moving telemetry | Speed and current are verified on a real ride against scooter readings; unit switching still matches. | Open | Stationary only |
| Battery and charging | A full charge and discharge cycle is recorded; charge inference and current sign are validated. | Open | Partial implementation; unverified |
| Controls | Lock, cruise, speed limit, start mode, display units, brightness, and electronic brake are individually hardware-verified or removed from the UI. | Open | Light verified; others experimental |
| iPad and accessibility | Trips, Battery, and Settings render without clipping in light/dark, and VoiceOver labels pass device review. | Open | No device visual record |
| Safety behavior | Lock/background/relaunch reconnect is exercised on hardware; app never sends unbind, reset, or OTA commands. | Open | Protocol guard exists; reconnect needs hardware proof |

---

## Revenue-ready gate (100% definition)

Status: **Open**. No revenue model or purchase path exists. 100% means every existing roadmap item plus every row below is Done with linked evidence.

| Gate | Done when | Status | Evidence |
|---|---|---|---|
| R1 Offer and entitlement | Revenue model chosen: paid download, one-time unlock, or subscription. Free limits and StoreKit entitlement checks are defined; no account required unless explicitly justified. | Open | None |
| R2 Purchase operations | Product approved; purchase, restore, renewal/cancel where applicable, refund, and offline entitlement behavior pass StoreKit sandbox and production smoke. | Open | None |
| R3 Conversion optimization | Selected model's funnel is defined: paid download uses store page → purchase → install → permission → connect → first ride; unlock/subscription uses store page → install → permission → connect → first ride → paywall. Pricing, offer, review prompt, variants, baseline, and experiment log exist. | Open | None |
| R4 Ad-ready acquisition funnel | Campaign links and App Store attribution connect click → install → selected-model payment step → first connect/ride → paid → retained. Store screenshots, preview video, ASO, and creative are final. | Open | None |
| R5 Telemetry infrastructure | Privacy-safe install, onboarding, connection, ride, purchase, crash, and retention events have a versioned schema, dashboards, alerts, consent, retention, and privacy-manifest tests. Serial, BLE frames, GPS, and battery history stay out. | Open | No funnel telemetry |
| R6 Operating readiness | Payouts/tax, pricing disclosures, support/refund path, App Store BLE review notes, safety disclaimer, and rollback plan are documented. | Open | None |
| R7 Store release | App Store approval, live paid product, purchase → entitlement → restore smoke, and first-ride hardware evidence are linked. | Open | Not submitted |
