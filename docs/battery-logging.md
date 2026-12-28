# Battery and charging logs

## What the app records

| Log | When | Interval | Fields |
|---|---|---|---|
| Ride samples (`TripStore`) | `Start ride` until `End ride` | 1 s | timestamp, GPS, scooter speed, battery %, voltage, current, temperature, gear |
| Connected sessions (`EnergyStore`) | Connected, outside a ride | 5 s | timestamp, battery %, voltage, current, temperature, speed, gear |

A gap over 60 s or a disconnect closes the session. A session appears in the
Battery tab and persists every 30 s once it has at least 60 s and a ≥1% battery
change, ≥0.5 Wh, or ≥0.1 V change. Unchanged idle sessions are never saved.

Data stays on the device under `Application Support/Scooter/`. Older trips from
before 1.0.5 decode with nil electrical fields and still show battery %/km.

## Calculations

- Battery change = `end % - start %`. Negative means drop.
- Battery rate = `delta % / duration`, shown in %/h.
- Trip consumption = drop in percentage points / GPS km.
- Signed energy = trapezoid integral of `voltage × current` over time.
  Intervals longer than 30 s are skipped so missing data is not treated as
  constant power.
- Average signed power = signed Wh / energy-covered hours.
- Charging is inferred: battery gain ≥1%, else voltage rise ≥0.15 V, else
  unknown current flow. Current direction while charging is not verified.

## What can be answered now

- Battery drop per trip, per km, and per hour.
- Voltage, current, and energy integral per trip once moving current is verified.
- Reported temperature during each ride, so warm and cool rides can be compared.
- Charging speed (%/h, W, Wh added) for any charge session where the app stays
  connected.

## What cannot be answered yet

- **Last night's charge:** no samples were recorded before this logger. The
  current 100% / 41.30 V reading is one state, not a charge curve.
- **True battery degradation (state of health):** the scooter does not expose
  BMS cycle count, design capacity, or cell voltages. `0x64`/`0x65`/`0x66`
  return empty acknowledgements. Apparent capacity from Wh ÷ ΔSOC is a rough
  estimate only because SOC is integer percent and current sign/scale while
  charging is unverified.
- **Cell versus controller temperature:** the 0x21 temperature byte reads 25–26 °C
  at room temperature; nothing confirms it is cell temperature rather than the
  controller. Ambient temperature is not recorded.
- **Cold-weather effect:** requires multiple rides at different reported
  temperatures. One warm ride cannot establish a cold-vs-warm difference.

## Collection checklist

1. Keep the app installed and connected while charging; confirm the Battery tab
   shows a charging session after about a minute of measurable change.
2. Note charger plug-in and unplug times and rough ambient temperature.
3. Start a ride for every trip so it lands in the trip log with GPS distance.
4. After a few rides and two charges at different temperatures, compare %/km,
   Wh/km, and charge W in the Battery tab.
