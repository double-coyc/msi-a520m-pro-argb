# OpenRGB issue draft

> **Status:** not filed yet. GitLab excludes Russia (along with Belarus, Iran,
> North Korea, Syria and Cuba) from its sign-up country list, so the reporter
> cannot create an account. Everything below is ready to paste by anyone who
> has a GitLab account.

Suggested title:

> MSI A520M PRO (MS-7D14): JRAINBOW1 only lights the first LED, brightness has no effect

Target: **GitLab** — the GitHub repository is a mirror with issues disabled:
<https://gitlab.com/CalcProgrammer1/OpenRGB/-/issues/new>

Suggested labels: `Motherboard`, `MSI`.

## Body

**Board:** MSI A520M PRO (MS-7D14), Mystic Light 185-byte HID interface,
`VID_1462` / `PID_7D14`.

**History:** the board was added after issue
[#5010](https://gitlab.com/CalcProgrammer1/OpenRGB/-/issues/5010), so it is
detected and the 185-byte controller is used — but the packet it sends does not
work on this board. This report is about that packet, not a duplicate device
request.

**Device:** 3 ARGB fans daisy-chained on JRAINBOW1 (3-pin 5V), ~18 LEDs total.

**OpenRGB version:** 1.1 (commit `8e16de2`, 2026-10-16), portable Windows x64
build on Windows 10 22H2 (19045).

### Actual behaviour

- OpenRGB detects the board and the `JRAINBOW1` zone with **6 LEDs**.
- Setting the zone to Static / any color lights **only the first LED** of the
  chain.
- The brightness slider has no visible effect.
- Direct mode also lights only the first LED.

MSI Center controls the same fans correctly: all LEDs light up and brightness
works, so the header and the fans are fine.

### Expected behaviour

The whole chain should follow the zone color and the brightness setting.

### What I found

I captured what MSI Center sends and reproduced it with a raw HID packet
(feature report `0x52`, 185 bytes, written twice with `save_data = 0` then
`save_data = 1`). The working packet differs from OpenRGB's in three ways:

1. **`speedAndBrightnessFlags` bit 7 (`0x80`) is set.**
   `flags = ((brightness << 2) & 0x7C) | 0x80`. Without bit 7 the controller
   ignores the zone.
2. **`cycle_or_led_num` for JRAINBOW1 is a value ≥ the real chain length**
   (e.g. `100`), not `6`.
3. **The ONBOARD zones (offsets 74..173) are filled with the same effect/color**
   and bit 7. On this board they appear to be part of the enable path for the
   ARGB output; leaving them untouched keeps the "one LED" behaviour.

With those three changes the entire chain lights up and brightness 0..10 works.

Relevant offsets in `FeaturePacket_185`:

| Offset | Field |
|---:|---|
| 31 | JRAINBOW1 zone (10 bytes) |
| 41 | JRAINBOW1 `cycle_or_led_num` |
| 74..173 | ONBOARD + ONBOARD_LED_1..9 |
| 184 | `save_data` |

Zone format: `effect` (1 = Static), R, G, B, `speedAndBrightnessFlags`, R2, G2,
B2, `colorFlags` (`0x80` = custom color), padding.

### Where to look

- `MSIMotherboard185Controller::UpdateZone` / `UpdateLed` — the `0x80` write-enable
  bit and the `Static` effect handling.
- `MSIMotherboard185Controller::SetupZones` — the JRAINBOW1 LED count comes out
  as 6; it should follow the configured chain length.
- `MSIMotherboard185Controller::SelectPerLedProtocol` — for JRAINBOW1 ≤ 40 LEDs
  the "sync" path is used, which may explain the single-LED behaviour on this
  board even in Direct mode.

I have not verified which exact code path is at fault, so the points above are
hypotheses based on the packet comparison, not a confirmed patch.

### Workaround

I published a standalone PowerShell tool that sends the working packet:
<https://github.com/double-coyc/msi-a520m-pro-argb>

Happy to test patches on the hardware.

---

## Notes before filing

- Searched the GitLab tracker for `7D14` and `A520M`. The only related entry is
  the closed device request #5010 (the board was added, then this packet bug
  surfaced), so this is not a duplicate.
- Copy everything from `## Body` down to the end of the `### Workaround` section.
- Version and OS are already filled in (OpenRGB 1.1, Windows 10 19045, BIOS 1.L0).
- Attach an OpenRGB debug log (`--loglevel 6`) if possible.
