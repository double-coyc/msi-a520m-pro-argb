# MSI A520M PRO (MS-7D14) — ARGB fan control over HID

Control the ARGB fans on the **JRAINBOW1** header of an **MSI A520M PRO (MS-7D14)**
directly over HID: full LED chain, working **brightness**, no MSI Center and no
OpenRGB.

[Русская версия](README.ru.md)

---

## The problem

With OpenRGB's Mystic Light (185-byte) driver this board lights **one LED per
fan** and the brightness slider does nothing. MSI Center works, so the hardware
and the header are fine — the difference is in the packet.

What the working packet does differently:

| Field | OpenRGB | MSI Center / this script |
|---|---|---|
| `speedAndBrightnessFlags` bit 7 (`0x80`) | not set | **set** — required, otherwise the zone is ignored |
| `cycle_or_led_num` for JRAINBOW1 | `6` | actual chain length (`100` is a safe value) |
| ONBOARD zones | left untouched | filled — acts as a master enable for the ARGB output |

Result: all LEDs in the chain light up and brightness actually applies.

Full packet layout, offsets and bit meanings: **[docs/protocol.md](docs/protocol.md)**.

## Tested on

| | |
|---|---|
| Motherboard | MSI A520M PRO (MS-7D14) |
| Header | JRAINBOW1 (3-pin 5V ARGB) |
| Fans | 3 × Formula V Line Air Mesh G6 Plus AR, daisy-chained (~18 LEDs total) |
| OS | Windows 10 Pro 22H2 (build 19045), Windows PowerShell 5.1 |
| HID device | `VID_1462` / `PID_7D14` |

## Requirements

- Windows 10/11 with PowerShell 5.1 (built in) — nothing to install.
- AMD chipset drivers, so the `HID\VID_1462&PID_7D14` device exists in Device Manager.
- The fans must be connected to **JRAINBOW1** (3-pin 5V), not JRGB1 (4-pin 12V).

Administrator rights are usually **not** required. If you get "access denied",
run the `.cmd` as administrator.

## Usage

```bat
:: defaults: color D735E0, brightness 5/10
set-fans.cmd

:: interactive: asks for color and brightness
set-fans-custom.cmd

:: explicit
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-fans.ps1 -Color D735E0 -Brightness 5
```

### Parameters

| Parameter | Default | Description |
|---|---|---|
| `-Color` | `D735E0` | `RRGGBB` hex color |
| `-Brightness` | `5` | `0..10` |
| `-LedCount` | `100` | LEDs reported to the board. Any value ≥ the real chain length works; max 200 |
| `-DryRun` | off | Build and hex-dump the packet without writing it |

Examples:

```powershell
.\set-fans.ps1 -Color FF0000 -Brightness 1
.\set-fans.ps1 -Color 00FF00 -Brightness 10 -LedCount 18
.\set-fans.ps1 -Color D735E0 -Brightness 5 -DryRun
```

Output on success:

```
OK: color #D735E0, brightness 5/10, JRAINBOW1 LEDs: 100
Readback: JRAINBOW1 color #D735E0, flags 0x14
Device: ... (\\?\HID#VID_1462&PID_7D14#...)
```

`flags 0x14` means brightness 5 (bits 2..6). `0x84` would be brightness 1.

### GUI

```bat
set-fans-gui.cmd
```

A small window with a color picker, a brightness slider (0..10) and the LED
count. It uses the same HID layer (`lib/MsiArgb.ps1`) and remembers the last
settings in `%APPDATA%\MsiArgbFans\settings.json`.

## Autostart (optional)

Settings are stored by the controller, so normally you only need to run this
once — or after MSI Center / OpenRGB overwrote the zone.

To reapply at every login:

1. `Win+R` → `shell:startup`
2. Put a shortcut to `set-fans.cmd` there.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `HID device (VID_1462 PID_7D14) not found` | Chipset drivers missing, or the board is a different model |
| Only the first LED lights | Fans are on JRGB1, or the packet was overwritten by OpenRGB — run the script again |
| Brightness does nothing | The zone was written by OpenRGB/MSI Center without bit 7 — run the script again |
| "Access denied" | Run as administrator |
| Color is wrong after using OpenRGB | OpenRGB writes its own packet on profile load. Re-run `set-fans.cmd` |

**Do not change the MSI A520M PRO device inside OpenRGB** — it will rewrite the
packet and you are back to one LED. MSI Center is fine, but it competes for the
same HID device.

## Scope and safety

This tool is written for **MS-7D14** only. The 185-byte Mystic Light layout is
shared by many MSI boards, but other models are untested and may map zones
differently.

The script:

- locates the device by `VID_1462` / `PID_7D14` only, so a different board is
  never opened by accident;
- reads the current settings report first and refuses to write if the device
  does not answer with report ID `0x52`;
- only writes RGB settings (no firmware, no fan curves, no voltages).

It does write the same color to the other zones of the packet (JRGB1, JPIPE,
JCORSAIR, ONBOARD, JRGB2) — that is what MSI Center does, and on this board the
ONBOARD zone is part of the enable path. If you have something connected to
JRGB1, it will follow the same color.

Use at your own risk. No warranty.

## How it works

`set-fans.ps1` opens the HID device with `CreateFileW`, builds a 185-byte
feature report (report ID `0x52`) and sends it twice with `HidD_SetFeature`:

1. `save_data = 0` — preview
2. ~120 ms later `save_data = 1` — commit

Every zone is set to effect `1` (Static), the requested color, the brightness
bits and `colorFlags = 0x80`. JRAINBOW1 additionally gets `cycle_or_led_num`.
Then the script reads the packet back and prints the result.

Details: [docs/protocol.md](docs/protocol.md).

## OpenRGB upstream

The real fix belongs in OpenRGB's `MSIMotherboard185Controller`. A ready-to-file
issue draft with the findings is in
[docs/openrgb-issue.md](docs/openrgb-issue.md) — it has not been filed yet,
because GitLab does not allow sign-ups from some regions. Ready-to-post versions
for the community are in [docs/reddit-post.md](docs/reddit-post.md) and
[docs/discord-post.md](docs/discord-post.md).

Posted to r/OpenRGB on 2026-12-04:
<https://www.reddit.com/r/OpenRGB/comments/1ycvg7w/msi_a520m_pro_ms7d14_openrgb_lights_only_the/>

Reposted to r/MSI_Gaming on 2026-12-06:
<https://www.reddit.com/r/MSI_Gaming/comments/1ye5rv9/msi_a520m_pro_ms7d14_found_why_openrgb_lights/>

Posted to the OpenRGB Discord (`#openrgb-tech-support`) on 2026-12-04:
<https://discord.com/channels/699861463375937578/722900386028978186/1578477881292488835>

Reposted to `#development` on 2026-12-06, as suggested there:
<https://discord.com/channels/699861463375937578/720417617109843988/1579057565772423279>

## License

MIT — see [LICENSE](LICENSE).
