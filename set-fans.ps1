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

$VendorId   = 0x1462
$ProductId  = 0x7D14
$ReportId   = 0x52
$PacketSize = 185

$vendorHex  = $VendorId.ToString('X4')
$productHex = $ProductId.ToString('X4')

$sig = @"
using System;
using System.Runtime.InteropServices;

public static class MsiArgbHid
{
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern IntPtr CreateFileW(string name, uint access, uint share,
        IntPtr security, uint disposition, uint flags, IntPtr template);

    [DllImport("hid.dll", SetLastError = true)]
    public static extern bool HidD_GetFeature(IntPtr device, byte[] buffer, uint length);

    [DllImport("hid.dll", SetLastError = true)]
    public static extern bool HidD_SetFeature(IntPtr device, byte[] buffer, uint length);

    [DllImport("hid.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool HidD_GetManufacturerString(IntPtr device, byte[] buffer, uint length);

    [DllImport("hid.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool HidD_GetProductString(IntPtr device, byte[] buffer, uint length);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr handle);
}
"@

if (-not ([System.Management.Automation.PSTypeName]'MsiArgbHid').Type) {
    Add-Type -TypeDefinition $sig
}

function Get-MsiHidPaths {
    $pattern = "HID\VID_$vendorHex&PID_$productHex*"

    Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
        Where-Object { $_.PNPDeviceID -like $pattern } |
        Select-Object -ExpandProperty PNPDeviceID -Unique |
        ForEach-Object {
            '\\?\' + ($_ -replace '\\', '#') + '#{4d1e55b2-f16f-11cf-88cb-001111000030}'
        }
}

function Get-HidString([IntPtr]$Device, [switch]$Manufacturer) {
    $raw = New-Object byte[] 256

    $ok = if ($Manufacturer) {
        [MsiArgbHid]::HidD_GetManufacturerString($Device, $raw, 256)
    } else {
        [MsiArgbHid]::HidD_GetProductString($Device, $raw, 256)
    }

    if (-not $ok) { return $null }

    $text = [Text.Encoding]::Unicode.GetString($raw)
    $nul  = $text.IndexOf([char]0)
    if ($nul -ge 0) { $text = $text.Substring(0, $nul) }

    return $text.Trim()
}

function Format-HexDump([byte[]]$Bytes, [int]$Width = 16) {
    $sb = New-Object System.Text.StringBuilder

    for ($i = 0; $i -lt $Bytes.Length; $i += $Width) {
        $null = $sb.Append(('{0:X3}: ' -f $i))
        $end = [Math]::Min($i + $Width, $Bytes.Length)
        for ($j = $i; $j -lt $end; $j++) {
            $null = $sb.Append(('{0:X2} ' -f $Bytes[$j]))
        }
        $null = $sb.AppendLine()
    }

    return $sb.ToString()
}

$handle   = [IntPtr]::Zero
$usedPath = $null
$product  = $null
$vendor   = $null

foreach ($path in Get-MsiHidPaths) {
    $h = [MsiArgbHid]::CreateFileW(
        $path,
        [uint32]3221225472,   # GENERIC_READ | GENERIC_WRITE
        [uint32]3,            # FILE_SHARE_READ | FILE_SHARE_WRITE
        [IntPtr]::Zero,
        [uint32]3,            # OPEN_EXISTING
        [uint32]0,
        [IntPtr]::Zero
    )

    if ($h -eq [IntPtr]::Zero -or $h -eq [IntPtr](-1)) { continue }

    $probe = New-Object byte[] $PacketSize
    $probe[0] = $ReportId

    if ([MsiArgbHid]::HidD_GetFeature($h, $probe, $PacketSize) -and $probe[0] -eq $ReportId) {
        $handle   = $h
        $usedPath = $path
        $product  = Get-HidString $h
        $vendor   = Get-HidString $h -Manufacturer
        break
    }

    [MsiArgbHid]::CloseHandle($h) | Out-Null
}

if ($handle -eq [IntPtr]::Zero) {
    throw ("MSI A520M PRO HID device (VID_{0} PID_{1}) not found. Install AMD chipset drivers and check Device Manager." -f $vendorHex, $productHex)
}

try {
    $packet = New-Object byte[] $PacketSize
    $packet[0] = $ReportId

    if (-not [MsiArgbHid]::HidD_GetFeature($handle, $packet, $PacketSize)) {
        throw "HidD_GetFeature failed (Win32 error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))."
    }

    # Sanity check: the device must answer with the Mystic Light settings report.
    if ($packet[0] -ne $ReportId) {
        throw ("Unexpected feature report 0x{0:X2} (expected 0x{1:X2}). Refusing to write." -f $packet[0], $ReportId)
    }

    $r = [Convert]::ToByte($Color.Substring(0, 2), 16)
    $g = [Convert]::ToByte($Color.Substring(2, 2), 16)
    $b = [Convert]::ToByte($Color.Substring(4, 2), 16)

    # speedAndBrightnessFlags:
    #   bits 0..1 = speed, bits 2..6 = brightness (0..10), bit 7 = write enable.
    # Without bit 7 the controller ignores the zone.
    $flags = [byte]((($Brightness -shl 2) -band 0x7C) -bor 0x80)

    function Set-Zone([byte[]]$Pkt, [int]$Offset, [byte]$R, [byte]$G, [byte]$B, [byte]$Flags) {
        $Pkt[$Offset]     = 1      # effect = Static
        $Pkt[$Offset + 1] = $R
        $Pkt[$Offset + 2] = $G
        $Pkt[$Offset + 3] = $B
        $Pkt[$Offset + 4] = $Flags
        $Pkt[$Offset + 5] = $R      # color2
        $Pkt[$Offset + 6] = $G
        $Pkt[$Offset + 7] = $B
        $Pkt[$Offset + 8] = 0x80   # colorFlags: use the custom color
        $Pkt[$Offset + 9] = 0
    }

    # JRGB1 (10 bytes)
    Set-Zone $packet 1 $r $g $b $flags

    # JPIPE1 / JPIPE2 (10 bytes each)
    Set-Zone $packet 11 $r $g $b $flags
    Set-Zone $packet 21 $r $g $b $flags

    # JRAINBOW1 (11 bytes) + LED count at offset 41
    Set-Zone $packet 31 $r $g $b $flags
    $packet[41] = [byte]$LedCount

    # JRAINBOW2 (11 bytes) + LED count at offset 52
    Set-Zone $packet 42 $r $g $b $flags
    $packet[52] = [byte]$LedCount

    # JCORSAIR (12 bytes): effect, color, fan flags, quantity, padding, is_individual
    $packet[53] = 1
    $packet[54] = $r
    $packet[55] = $g
    $packet[56] = $b
    $packet[57] = 0x28
    $packet[58] = 0
    $packet[59] = 0
    $packet[60] = 0
    $packet[61] = 0
    $packet[62] = 0
    $packet[63] = 0

    # JCORSAIR_OUTERLL120 (10 bytes)
    Set-Zone $packet 64 $r $g $b $flags

    # ONBOARD + ONBOARD_LED_1..9 (10 zones x 10 bytes, offsets 74..173).
    # On this board the ONBOARD zones act as a master enable for the ARGB output.
    for ($i = 0; $i -lt 10; $i++) {
        Set-Zone $packet (74 + $i * 10) $r $g $b $flags
    }

    # JRGB2 (10 bytes)
    Set-Zone $packet 174 $r $g $b $flags

    if ($DryRun) {
        Write-Host ("Dry run: color #{0}, brightness {1}/10, JRAINBOW1 LEDs {2}, flags 0x{3:X2}" -f `
            $Color.ToUpper(), $Brightness, $LedCount, $flags)
        Write-Host ("Device: {0} / {1}" -f $vendor, $product)
        Write-Host (Format-HexDump $packet)
        return
    }

    # MSI Center writes the packet twice: preview (save_data = 0), then commit (save_data = 1).
    $packet[184] = 0
    if (-not [MsiArgbHid]::HidD_SetFeature($handle, $packet, $PacketSize)) {
        throw "HidD_SetFeature (preview) failed (Win32 error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))."
    }

    Start-Sleep -Milliseconds 120

    $packet[184] = 1
    if (-not [MsiArgbHid]::HidD_SetFeature($handle, $packet, $PacketSize)) {
        throw "HidD_SetFeature (commit) failed (Win32 error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))."
    }

    Start-Sleep -Milliseconds 300

    $readback = New-Object byte[] $PacketSize
    $readback[0] = $ReportId
    [MsiArgbHid]::HidD_GetFeature($handle, $readback, $PacketSize) | Out-Null

    Write-Host ("OK: color #{0}, brightness {1}/10, JRAINBOW1 LEDs: {2}" -f `
        $Color.ToUpper(), $Brightness, $LedCount)
    Write-Host ("Readback: JRAINBOW1 color #{0:X2}{1:X2}{2:X2}, flags 0x{3:X2}" -f `
        $readback[32], $readback[33], $readback[34], $readback[35])
    Write-Host ("Device: {0} {1} ({2})" -f $vendor, $product, $usedPath)
}
finally {
    if ($handle -ne [IntPtr]::Zero) {
        [MsiArgbHid]::CloseHandle($handle) | Out-Null
    }
}
