# Voltix BLE protocol — recovered spec

Target: HopCycle W3 Max (1000W, 25 MPH) electric scooter.
Source evidence: decompiled `com.world.voltix` (Voltix app v1.0.12), classes
`BleComCons.java`, `blue/o.java` (frame builder), `BleVModel.java` (response
parser), `BleDataService.java` (GATT wiring).

Provenance: **binary-based** (DEX recovered from the shipped Android APK).

---

## 1. GATT layout

| Role | UUID | Use |
|---|---|---|
| Service | `0000FF60-0000-1000-8000-00805F9B34FB` | single service |
| Notify (scooter → phone) | `0000FF61-0000-1000-8000-00805F9B34FB` | subscribe here, receive all data |
| Write (phone → scooter) | `0000FF62-0000-1000-8000-00805F9B34FB` | send commands here |

- Notification CCCD: standard `00002902-0000-1000-8000-00805F9B34FB` (0x2902).
- The app requests MTU 512 after connect.

Note the naming is counter-intuitive: the app's constant `READ_CHARACTER_UUID_CUS`
(=FF61) is the one you **subscribe** to; `WRITE_CHARACTER_UUID_CUS` (=FF62) is the
one you **write** to.

## 2. Write frame format

Every command is one frame:

```
[1A][A1] [CMD] [PARAM] [LEN] [PAYLOAD...] [CRC lo][CRC hi] [1F][F1]
```

- Byte 0–1: header `0x1A 0xA1`
- Byte 2: command code (see table)
- Byte 3: param byte (fixed per command, listed below)
- Byte 4: payload length in bytes (0 if no payload)
- Byte 5..(4+len): payload
- Next 2 bytes: CRC-16/MODBUS, **little-endian (low byte first)**
- Last 2 bytes: footer `0x1F 0xF1`

CRC-16/MODBUS over exactly bytes `[CMD][PARAM][LEN][PAYLOAD...]` (i.e. byte 2 up to
and including the last payload byte). Polynomial `0xA001`, init `0xFFFF`. The app's
`((65280 & i5) >> 8) | ((i5 & 255) << 8)` in `blue/o.java` emits the CRC low byte
first, then high byte (little-endian).

Total frame length = 9 + payload_len.

### CRC (Python reference)

```python
def crc16_modbus(data: bytes) -> int:
    crc = 0xFFFF
    for b in data:
        crc ^= b
        for _ in range(8):
            if crc & 1:
                crc = (crc >> 1) ^ 0xA001
            else:
                crc >>= 1
    return crc  # append as little-endian: crc & 0xFF, then crc >> 8
```

### Frame builder (Python reference)

```python
HEADER = b"\x1A\xA1"
FOOTER = b"\x1F\xF1"

def build_frame(cmd: int, param: int, payload: bytes = b"") -> bytes:
    body = bytes([cmd, param, len(payload)]) + payload
    crc = crc16_modbus(body)
    # CRC goes out little-endian (low byte first) — matches the app's byte swap.
    return HEADER + body + bytes([crc & 0xFF, crc >> 8]) + FOOTER
```

## 3. Command table

Recovered verbatim from `BleComCons.java`. Params are the `*_PA/*_PARAM` constants.
Decimal and hex both shown.

| Cmd | Hex | Name | Param | Payload | Purpose |
|---|---|---|---|---|---|
| 16 | 0x10 | APP_HEAR | 1 | — | heartbeat (no payload) |
| 32 | 0x20 | Meter11 | — | — | meter selector 1 |
| 33 | 0x21 | Meter22 | — | — | meter selector 2 |
| 48 | 0x30 | APP_CONNECT_AC | 2 | `[0x01]` | connect/accredit car |
| 49 | 0x31 | APP_POWERON | 2 | — | power state |
| 50 | 0x32 | APP_LOCK_AL | 2 | `[type]` or `[type, 4×digit]` | lock / unlock (type 0 = toggle, 1 = set pwd, digits only when a 4-digit password is present) |
| 51 | 0x33 | APP_LIGHT_AL | 2 | light params | lights |
| 52 | 0x34 | APP_GAUGE_BRIGHTNESS_BS | 2 | `[level]` | gauge brightness |
| 53 | 0x35 | APP_ELECTRIC_GEAR_GE | 2 | `[gear, sub]` | speed gear |
| 54 | 0x36 | APP_SPEED_LIMIT_GE | 2 | `[kmh]` | speed limit |
| 55 | 0x37 | APP_ELECTRONIC_BR | 2 | `[level]` | electronic brake level |
| 56 | 0x38 | APP_CRUISE_GE | 2 | `[gear, mode]` | cruise control |
| 57 | 0x39 | APP_START_SP | 2 | `[a, b]` | single-trip mode |
| 58 | 0x3A | APP_SET_SN_SN | 2 | serial bytes | set serial number |
| 59 | 0x3B | APP_DRIVE_DR | 2 | `[mode]` | drive mode |
| 60 | 0x3C | APP_UNIT_UN | 2 | `[unit]` | display unit |
| 62 | 0x3E | APP_SINGLE_MILE | — | — | single mileage |
| 65 | 0x41 | APP_CURRENT_USER_CAR | 2 | `[0/1]` | is-current-user's-car flag |
| 66 | 0x42 | APP_UNBIND_RESET | 2 | — | force unbind/reset *(danger)* |
| 67 | 0x43 | APP_DISABLED_STATE_RESET | 2 | — | disabled-state reset *(danger)* |
| 69 | 0x45 | APP_NAV_SCREEN | 2 | — | nav screen |
| 70 | 0x46 | START_APP_NAV_SCREEN | 2 | `[0/1]` | start/end nav |
| 71 | 0x47 | SET_SMART_LOCK | 2 | `[0/1]` | smart lock on/off |
| 96 | 0x60 | APP_QUERY_CAR_CAR | 1 | `[sub]` | query car status/speed (periodic) |
| 97 | 0x61 | APP_QUERY_SN_SN | 1 | — | query serial |
| 98 | 0x62 | APP_QUERY_SPEED_LI | 1 | — | query speed limit |
| 99 | 0x63 | APP_QUERY_LI | 1 | — | query lights |
| 100 | 0x64 | APP_QUERY_BMS_VOLTAGE | 1 | `[type]` | query BMS voltage |
| 101 | 0x65 | APP_QUERY_BMS_INFO | 1 | `[type]` | query BMS info |
| 102 | 0x66 | APP_QUERY_PRO_VO | 1 | `[type]` | query firmware CRC/version |
| 103 | 0x67 | APP_QUERY_LOCK_PASSWORD | 1 | — | query lock password |
| 0x91 | 0x91 | APP_START_OTA | 1 | — | start OTA *(danger)* |
| 0x92 | 0x92 | APP_DATA_OTA | 1 | data | OTA data *(danger)* |
| 0x93 | 0x93 | APP_QUERY_OTA | 1 | — | query OTA status |

**Do not send** 0x42 (unbind), 0x43 (disabled reset), or the OTA commands (0x91–0x93)
unless you know exactly what you are doing. The "DO NOT BIND" lockout reports come
from the app's bind/unbind lifecycle, and these are the commands that touch it.

## 4. Response / notify frame format

The scooter answers with the same framing, but in the response the **length** byte is
at index 4 and payload starts at index 5:

```
[1A][A1] [CMD_echo] [PARAM] [LEN] [PAYLOAD...] [CRC lo][CRC hi] [1F][F1]
```

`byte[2]` is the command code being answered.

### Query-car response (cmd 0x60) — the periodic telemetry

This is what the dashboard reads. Layout (indexes into the notify payload):

| Offset | Meaning | Decode |
|---|---|---|
| 5 | light status | 8 flags |
| 6 | status byte 1 | brake / lock / cruise / charge / low-power flags |
| 7 | fault code | 0 = none |
| 8 | remaining battery | % (0–100) |
| 9 | speed low byte | part of speed |
| 12 | current speed limit | km/h |
| 13 | speed high bits | 2 high bits of speed (see below) |
| 14–15 | BMS / misc | — |

Ber. byte 9 assembled with 2 bits from byte 13: speed = (byte9 | (2bit << 8)) × 0.1 km/h.

#### Voltage / current block (Meter 2, also in cmd 0x60)
| Offset | Meaning | Decode |
|---|---|---|
| 5–6 | ? | — |
| 7–8 | voltage | `u16_le × 0.01` V |
| 9–10 | current | `u16_le × 0.01` A |
| 11–12 | capacity | `u16_le × 0.1` |
| 13–14 | ? | — |
| 15 | ? | — |
| 16 | temp | × 0.1 °C |

Confidence: the offsets and scale factors above are copied from the decompiled
parser. The exact telemetry header/length for the W3 Max's specific controller may
vary slightly by firmware; treat the query-car layout as **high confidence** for the
Voltix app family, **verify against your scooter** before trusting every field.

## 5. Connection sequence (as the app does it)

1. Scan for BLE device (name advertised by the controller; often contains part of the
   MAC).
2. Connect.
3. Request MTU 512.
4. Subscribe (enable notification) on `FF61`.
5. Send `0x30` connect command with payload `[0x01]`, then repeat once ~1 s later.
6. Send heartbeat `0x10` (no payload).
7. Periodically send `0x60` query-car; the scooter streams telemetry back on FF61.

The bind/unbind + account logic lives **above** this BLE layer (server calls, login
tokens). None of it is needed to connect and read telemetry at the BLE level; our
client skips it entirely, which is exactly why it cannot soft-lock your scooter like
the app's unbind flow does.

## 6. Known unknowns

- The advertised BLE device name for the W3 Max's exact controller is not in the app
  binary (it filters by a name the firmware advertises). Scan and we get it live.
- The precise field layout of the query-car packet may differ by controller firmware
  (the app handles several brands: Dremax, Roma, Nomad, S1, XC devices). The field
  offsets shown are the generic path.
---

## 7. Live W3 Max captures (2026-12-28, firmware not exposed)

Device: Bluetooth name `W3MAX-US`, peripheral UUID
`1F38EF20-0A0C-12E1-AE7F-853A43DDBD99`, iOS 27.3 on iPad, Scooter app Debug.
All values below came from FF61 notifications while the scooter was stationary.

### 7.1 Message type in the PARAM byte

The W3 Max uses byte 3 as a message type:

| PARAM | Direction | Meaning observed live |
|---|---|---|
| `0x01` | phone → scooter | query request |
| `0x02` | phone → scooter | write / command request |
| `0x03` | scooter → phone | periodic telemetry push (0x20, 0x21) |
| `0x04` | scooter → phone | data reply (0x61, 0x62) |
| `0x05` | scooter → phone | acknowledgement; payload empty or `[01]` |

Acknowledgements observed: `0x30` with `[01]`, and empty `0x10`, `0x35`,
`0x3E`, `0x60`, `0x63`, `0x64`, `0x65`, `0x66`. The app ignores `0x05`
payloads for telemetry decoding so an empty acknowledgement cannot erase data.

### 7.2 Periodic meter-1 push — cmd `0x20`, PARAM `0x03`, LEN 18

Offsets are into the 18-byte payload (frame byte 5 = payload offset 0).

| Offset | Observed | Decode | Confidence |
|---|---|---|---|
| 0 | `00` off, `18` on | light flags | bit 3 (`0x08`) = `largeLight`, verified with 0x33 light commands |
| 1 | `00` | status flags | locked / cruise / charging bits remain unverified |
| 2 | `00` | fault code | high (generic parser; always 0 live) |
| 3 | `64` | battery % (`<=100`) | high |
| 4 | `00` | speed low byte | high (stationary; speed while moving not yet tested) |
| 5–6 | `00 00` | unknown | — |
| 7 | `23` | speed limit 35 km/h; UI shows 22 mph | high |
| 8 | `00` | low 2 bits = speed high bits (×0.1 km/h total) | high; upper 6 bits unresolved |
| 9 | `00` | unknown | — |
| 10 | `08`–`0B` | low 2 bits = gear 0–3 | verified by sending 0x35 gear 0,1,2,3 and restoring 3 |
| 11 | `40` | constant while stationary | unknown; 0x0840–0x0B40 may be a 16-bit field, unconfirmed |
| 12 | `22` | constant 34 | unknown; possibly temperature °C, unconfirmed |
| 13–14 | `30 30` | ASCII "00" | unknown; constant at rest |
| 15 | `01` | constant at rest | unknown |
| 16–17 | `03 03` | constant at rest | unknown |

### 7.3 Periodic meter-2 push — cmd `0x21`, PARAM `0x03`, LEN 18

| Offset | Observed | Decode | Confidence |
|---|---|---|---|
| 0–1 | `00 00` | unknown | — |
| 2–3 | `22 10`, once `2C 10` | voltage u16 little-endian ×0.01 V: 4130 → 41.30 V, 4140 → 41.40 V | high |
| 4–5 | `00 00` | current u16 little-endian ×0.01 A: 0.00 A at rest | scale high; moving current not tested |
| 6–7 | `00 00` | unknown | — |
| 8–9 | `60 03` | little-endian 864, constant at rest | unknown; do not display |
| 10–13 | `00 00 00 00` | unknown | — |
| 14 | `19` / `1A` | temperature °C as an integer: 25 / 26 °C | high; alternates around room temperature |
| 15 | `0F` | constant 15 | unknown; 15 Ah pack is a hypothesis, not confirmed |
| 16–17 | `03 03` | constant at rest | unknown |

The generic parser's temperature offset (payload[11] ×0.1) is wrong for this
controller. Live 0x21 uses payload[14] ×1.0. The app passes
`tempOffset: 14, tempScale: 1.0` for live pushes.

### 7.3a Light command and acknowledgement

Voltix 1.1.4 sends `0x33`, PARAM `0x02`, six payload bytes. Verified live on
Luke's W3 Max on 2026-12-28:

| Action | CMD..payload | Sent frame |
|---|---|---|
| Light ON | `33 02 06 00 FA 00 00 00 00` | `1A A1 33 02 06 00 FA 00 00 00 00 75 CC 1F F1` |
| Light OFF | `33 02 06 00 00 00 00 00 00` | `1A A1 33 02 06 00 00 00 00 00 00 AD D8 1F F1` |

The scooter acknowledges with `1A A1 33 05 00 FF 55 1F F1`. The next meter-1
push changes payload byte 0 from `00` to `18` after ON, and back to `00` after
OFF. Voltix's `ed.k` decoder maps payload byte 0 bits as mood, right, left,
rear, `largeLight`; `largeLight` is bit 3 (`0x08`). Physical light operation and
telemetry state were confirmed.

### 7.4 Query replies

| Cmd | Reply | Result |
|---|---|---|
| `0x61` query serial | PARAM `0x04`, LEN 7, payload 7 zero bytes | No serial returned; app does not overwrite |
| `0x62` query speed limit | PARAM `0x04`, LEN 2, payload `0A 1E` for sub 0 and sub 1 | Format is not the generic single byte; app ignores it and keeps the 35 km/h from 0x20 |
| `0x63` query lights | PARAM `0x05`, empty | acknowledgement only |
| `0x64` BMS voltage | PARAM `0x05`, empty for sub 0, 1, 2, 3 | unsupported / no data |
| `0x65` BMS info | PARAM `0x05`, empty for sub 0, 1, 2, 3 | unsupported / no data |
| `0x66` firmware | PARAM `0x05`, empty for sub 0, 1, 2, 3 | firmware not exposed over this protocol |
| `0x3E` single trip | PARAM `0x05`, empty | acknowledgement only |
| `0x60` query car, sub 1/2 | PARAM `0x05`, empty | no reply data; rely on passive pushes |

### 7.5 Checksum caveat

The phone → scooter frames use CRC-16/MODBUS and `Voltix.crcOK` validates them.
The scooter → phone frames do not match CRC-16/MODBUS, CCITT-FALSE, XMODEM,
KERMIT, X25, ARC, USB, DNP, or common 16-bit polynomial/seed combinations
tested over CMD..payload. The two bytes before `1F F1` are treated as an
opaque trailing word on receive. The app accepts structurally valid frames
that end in `1F F1`; meter pushes are accepted without a CRC match.

### 7.6 Connection and restoration

- Default scan must not pass FF60 to `scanForPeripherals`. The W3 Max was not
  returned under a CoreBluetooth service filter. Scan unfiltered, then filter
  in software by `W3MAX` / `VOLTIX` / `13795` name fragments or advertised FF60.
- A restored CoreBluetooth connection (`willRestoreState`) can arrive with
  cached FF60 service and FF61/FF62 characteristics. Use the cached GATT,
  enable notifications if needed, and send connect/heartbeat/query setup.
- Observed connect sequence: `0x30` twice, `0x10` heartbeat, then `0x61`,
  `0x62`, `0x63`, `0x64`, `0x65`, `0x66`, `0x3E`. Telemetry begins
  immediately and streams at about 3 frames/s without sending `0x60`.
