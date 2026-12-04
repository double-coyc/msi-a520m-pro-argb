# Mystic Light 185-byte HID protocol (as used by MS-7D14)

Notes collected by sniffing what MSI Center sends to an **MSI A520M PRO
(MS-7D14)** and by testing packets against the board. Enough to reproduce the
behaviour without MSI Center.

## Transport

| | |
|---|---|
| HID VID / PID | `0x1462` / `0x7D14` |
| Usage page / usage | `0xFF00` / `0x0001` (vendor-defined) |
| Report type | Feature |
| Report ID | `0x52` |
| Report size | 185 bytes (including the report ID) |
| API | `HidD_GetFeature` / `HidD_SetFeature` |

The device also answers on report ID `0x53` (`0x25 0x06 ...` header) — that is
the per-LED direct-mode path used by OpenRGB. It is not needed for a static
color on the whole chain.

## Packet layout

`FeaturePacket_185`, 185 bytes:

| Offset | Size | Field |
|---:|---:|---|
| 0 | 1 | report ID = `0x52` |
| 1 | 10 | `JRGB1` |
| 11 | 10 | `JPIPE1` |
| 21 | 10 | `JPIPE2` |
| 31 | 11 | `JRAINBOW1` (10-byte zone + LED count at 41) |
| 42 | 11 | `JRAINBOW2` (10-byte zone + LED count at 52) |
| 53 | 12 | `JCORSAIR` |
| 64 | 10 | `JCORSAIR_OUTERLL120` |
| 74 | 10 | `ONBOARD` |
| 84 | 10 | `ONBOARD_LED_1` |
| … | … | `ONBOARD_LED_2..9` up to offset 173 |
| 174 | 10 | `JRGB2` |
| 184 | 1 | `save_data` |

### Zone data (10 bytes)

| Offset | Field |
|---:|---|
| +0 | `effect` — `1` = Static |
| +1 | R |
| +2 | G |
| +3 | B |
| +4 | `speedAndBrightnessFlags` |
| +5 | R2 |
| +6 | G2 |
| +7 | B2 |
| +8 | `colorFlags` — `0x80` = use the custom color |
| +9 | padding |

### Rainbow zone data (11 bytes)

Same 10 bytes as above, plus:

| Offset | Field |
|---:|---|
| +10 | `cycle_or_led_num` — number of LEDs in the chain |

For JRAINBOW1 that byte is packet offset **41**, for JRAINBOW2 — offset **52**.

### `speedAndBrightnessFlags`

| Bits | Meaning |
|---|---|
| 0..1 | speed (0..2) |
| 2..6 | brightness (0..10) |
| 7 | write enable — **must be 1**, otherwise the zone is ignored |

```
flags = ((brightness << 2) & 0x7C) | 0x80
```

| Brightness | Flags |
|---:|---|
| 1 | `0x84` |
| 5 | `0x94` |
| 10 | `0xA8` |

Note: after the controller applies the packet, a read-back returns the flags
with bit 7 cleared (e.g. `0x14` for brightness 5) — that is normal, bit 7 is a
write trigger, not a stored state.

## Write sequence

MSI Center always writes the packet **twice**:

1. `save_data = 0` — preview, the controller validates the packet
2. wait ≥ 50 ms (120 ms is used here)
3. `save_data = 1` — commit, settings are stored

A single write with `save_data = 1` is not reliable. Without the preview step
the controller sometimes ignores the packet.

## Why OpenRGB lights only one LED

For this board OpenRGB's `MSIMotherboard185Controller` (185-byte driver):

1. does not set bit 7 in `speedAndBrightnessFlags`, so the controller skips the
   zone and keeps whatever was there (the first LED's color);
2. reports `cycle_or_led_num = 6` for JRAINBOW1 — the real chain is longer
   (3 fans × 6 LEDs ≈ 18), so only the first LED gets data;
3. leaves the ONBOARD zones untouched, while on this board they are part of the
   path that enables the ARGB output.

Filling the ONBOARD zones, setting `cycle_or_led_num` to a value ≥ the real
chain length and setting bit 7 makes the whole chain work, brightness included.

## Values that were verified on hardware

| Test | Result |
|---|---|
| JRGB1 zone color, Static | fans change color (JRGB1 zone also drives the ARGB header on this board) |
| JRAINBOW1 zone color only | no visible effect |
| JRAINBOW1, `cycle_or_led_num = 6` | 1 LED |
| JRAINBOW1, `cycle_or_led_num = 100`, bit 7 set | all LEDs |
| brightness 10 → 1 | visibly dimmer, same LEDs |
| Direct mode (`0x53`) via OpenRGB | 1 LED (not investigated further) |
