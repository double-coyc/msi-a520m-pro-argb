# Reddit post for r/OpenRGB

**Posted 2026-12-04**, flair `Help - Workaround Found`:
<https://www.reddit.com/r/OpenRGB/comments/1ycvg7w/msi_a520m_pro_ms7d14_openrgb_lights_only_the/>

**Reposted 2026-12-06** in r/MSI_Gaming (Reddit suggested that community),
flair `Troubleshooting`, as a shorter summary linking back to the original:
<https://www.reddit.com/r/MSI_Gaming/comments/1ye5rv9/msi_a520m_pro_ms7d14_found_why_openrgb_lights/>

Subreddit: <https://www.reddit.com/r/OpenRGB/>

## Title

MSI A520M PRO (MS-7D14): OpenRGB lights only the first ARGB LED and ignores brightness — root cause + working raw-HID workaround

## Body

I spent a while debugging ARGB on my MSI A520M PRO (MS-7D14) and found why
OpenRGB's Mystic Light 185-byte driver fails on this board. Posting in case it
helps someone else, and in case a maintainer wants to fix it upstream.

**Symptom**

- 3 ARGB fans daisy-chained on JRAINBOW1, about 18 LEDs total.
- OpenRGB detects the zone with 6 LEDs and lights only the first one.
- The brightness slider does nothing.
- MSI Center controls all LEDs and brightness correctly, so the header and the
  fans are fine.

**Root cause (from comparing packets)**

1. `speedAndBrightnessFlags` bit 7 (`0x80`) is not set. Without it the
   controller ignores the zone entirely.
2. `cycle_or_led_num` for JRAINBOW1 is `6` instead of the real chain length.
3. The ONBOARD zones (offsets 74..173) are left untouched; on this board they
   are part of the path that enables the ARGB output.

The packet that works is a feature report `0x52`, 185 bytes, with
`flags = ((brightness << 2) & 0x7C) | 0x80`, `cycle_or_led_num = 100`, ONBOARD
zones filled, written twice (`save_data = 0`, then `save_data = 1`).

**Workaround**

I published a small PowerShell tool that sends that packet directly over HID,
no MSI Center and no OpenRGB needed — CLI plus a GUI with a color picker and a
brightness slider:
<https://github.com/double-coyc/msi-a520m-pro-argb>

Protocol notes with every offset and bit are in `docs/protocol.md` in that repo.

**Upstream**

The full issue draft is in `docs/openrgb-issue.md` in the same repo. GitLab
does not accept sign-ups from my region, so I cannot file it myself — if
someone with a GitLab account could post it, that would help everyone with this
board. Tested with OpenRGB 1.1 (commit `8e16de2`), Windows 10 22H2.

Cross-post welcome; the more MSI 185-byte boards confirm it, the more likely it
gets fixed properly.
