# Discord post for the OpenRGB server

**Posted 2026-12-04** in `#openrgb-tech-support`:
<https://discord.com/channels/699861463375937578/722900386028978186/1578477881292488835>

**Reposted 2026-12-06** in `#development` after Kasslim suggested it there:
<https://discord.com/channels/699861463375937578/720417617109843988/1579057565772423279>

Invite: <https://discord.gg/AQwjJPY>. Post in a support/help channel, not in a
general chat. Keep it under 2000 characters, no tables.

---

MSI A520M PRO (MS-7D14) + OpenRGB: only the first ARGB LED lights and brightness is ignored — found the cause.

3 ARGB fans on JRAINBOW1 (~18 LEDs). OpenRGB detects the zone with 6 LEDs, lights one, and the brightness slider does nothing. MSI Center drives all of them fine, so it is the packet, not the hardware.

What is different in the packet that works (feature report 0x52, 185 bytes):
1. `speedAndBrightnessFlags` bit 7 (0x80) is set — without it the zone is ignored.
2. `cycle_or_led_num` for JRAINBOW1 is the real chain length, not 6.
3. ONBOARD zones (offsets 74..173) are filled; on this board they are part of the enable path.

Workaround (CLI + GUI, no MSI Center/OpenRGB): https://github.com/double-coyc/msi-a520m-pro-argb
Protocol notes: docs/protocol.md in the repo.

Full issue text is in docs/openrgb-issue.md. GitLab does not accept sign-ups from my region, so I cannot open the issue myself — if a maintainer or anyone with a GitLab account wants to file it, the text is ready. Tested with OpenRGB 1.1 (8e16de2), Windows 10 22H2.
