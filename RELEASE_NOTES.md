# Scooter 1.0.5 — TestFlight / ASC “What to Test”

Paste into App Store Connect → TestFlight → What to Test (or use as GitHub release notes seed).

## What’s new

- Live W3 Max telemetry: battery %, voltage, current, temperature, gear, speed limit.
- Battery tab: per-trip battery drop (%/km, Wh/km, reported temp) and automatic 5 s charge and discharge sessions (%/h, W).
- Ride samples now store voltage, current, temperature, and gear alongside GPS and battery percent.
- Trips, Battery, and Settings now use full-width navigation on iPad instead of an empty split-view pane.
- Fixed connection restore: cached FF60 GATT reconnects instead of stalling on “Discovering services”.
- Fixed discovery: scan unfiltered, then match W3 names or FF60 in software.
- Temperature now shows 25/26 °C, not 2.5 °C (raw byte is whole degrees on 0x21).
- Speed-limit reply no longer overwrites the 35 km/h live value.
- Debug BLE log is opt-in with `-bleDebug` in Release, on in Debug; visible in Files under Documents/ble-debug.log.

## Verified on Luke’s iPad + W3 Max (stationary)

- Connected and auto-reconnected from cached GATT.
- Dashboard showed 100% battery, 41.30 V, 0.00 A, 25.0 °C, 0.0 mph / 0.0 km/h, Limit 22 mph.
- Periodic 0x20/0x21 pushes parsed about 3×/s; gear 0–3 verified with 0x35 and restored to 3.

## Battery logging limits

- Battery tab records charging only while the app is connected. Last night's charge was not recorded.
- Charging is inferred from battery/voltage change; current sign while charging is not hardware-verified.
- True state of health, BMS cycle count, ambient temperature, and cell-level temperature are not exposed by this controller.
- See docs/battery-logging.md.

## Not verified / known limits

- Speed and current while moving still need a ride test.
- Light toggle has not changed the scooter light; treat light, lock, cruise, speed limit, and other controls as experimental.
- Firmware, serial, BMS info, and trip queries return empty acknowledgements on this W3 Max.
- Scooter reply trailing check word is not CRC-16/MODBUS.

## Build / tag

- Marketing version: **1.0.5**
- Tag to upload: `ios-v1.0.5` (CI sets build number from `github.run_number + 20261104000000`)
