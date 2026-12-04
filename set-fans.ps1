<#
.SYNOPSIS
    Control ARGB fans on an MSI A520M PRO (MS-7D14) over raw HID.

.DESCRIPTION
    Sends a Mystic Light 185-byte feature report (report ID 0x52) directly to
    the motherboard, the same way MSI Center does. No MSI Center, no OpenRGB.

    Target board:  MSI A520M PRO (MS-7D14), HID VID_1462 PID_7D14.
    Target header: JRAINBOW1 (3-pin 5V ARGB).

    The HID device is located by VID/PID, so the internal device path may
    change after a Windows reinstall.

.PARAMETER Color
    RRGGBB hex color. Default: D735E0.

.PARAMETER Brightness
    Brightness 0..10. Default: 5.

.PARAMETER LedCount
    Number of LEDs reported for JRAINBOW1/JRAINBOW2. Default: 100.
    Any value >= the real chain length works. JRAINBOW1 max is 200.

.PARAMETER DryRun
    Build and print the packet without writing it to the device.

.EXAMPLE
    .\set-fans.ps1

.EXAMPLE
    .\set-fans.ps1 -Color FF0000 -Brightness 1

.EXAMPLE
    .\set-fans.ps1 -Color D735E0 -Brightness 5 -LedCount 100
#>

[CmdletBinding()]
param(
    [ValidatePattern('^[0-9A-Fa-f]{6}$')]
    [string]$Color = 'D735E0',

    [ValidateRange(0, 10)]
    [int]$Brightness = 5,

    [ValidateRange(1, 200)]
    [int]$LedCount = 100,

    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\lib\MsiArgb.ps1"

$result = Set-MsiArgbColor -Color $Color -Brightness $Brightness -LedCount $LedCount -DryRun:$DryRun

if ($DryRun) {
    Write-Host ("Dry run: color #{0}, brightness {1}/10, JRAINBOW1 LEDs {2}, flags 0x{3:X2}" -f `
        $result.Color, $result.Brightness, $result.LedCount, $result.Flags)
    Write-Host ("Device: {0} / {1}" -f $result.Vendor, $result.Product)
    Write-Host (Format-MsiArgbHexDump $result.Packet)
    return
}

Write-Host ("OK: color #{0}, brightness {1}/10, JRAINBOW1 LEDs: {2}" -f `
    $result.Color, $result.Brightness, $result.LedCount)
Write-Host ("Readback: JRAINBOW1 color #{0}, flags 0x{1:X2}" -f `
    $result.ReadbackColor, $result.ReadbackFlags)
Write-Host ("Device: {0} {1} ({2})" -f $result.Vendor, $result.Product, $result.Device)
