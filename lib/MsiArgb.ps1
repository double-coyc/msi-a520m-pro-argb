# Shared HID layer for MSI A520M PRO (MS-7D14) ARGB control.
# Dot-source from a script: . "$PSScriptRoot\lib\MsiArgb.ps1"

$script:MsiArgbVendorId   = 0x1462
$script:MsiArgbProductId  = 0x7D14
$script:MsiArgbReportId   = 0x52
$script:MsiArgbPacketSize = 185

$script:MsiArgbVendorHex  = $script:MsiArgbVendorId.ToString('X4')
$script:MsiArgbProductHex = $script:MsiArgbProductId.ToString('X4')

$script:MsiArgbSignature = @"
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
    Add-Type -TypeDefinition $script:MsiArgbSignature
}

function Get-MsiArgbHidPaths {
    $pattern = "HID\VID_$script:MsiArgbVendorHex&PID_$script:MsiArgbProductHex*"

    Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
        Where-Object { $_.PNPDeviceID -like $pattern } |
        Select-Object -ExpandProperty PNPDeviceID -Unique |
        ForEach-Object {
            '\\?\' + ($_ -replace '\\', '#') + '#{4d1e55b2-f16f-11cf-88cb-001111000030}'
        }
}

function Get-MsiArgbHidString([IntPtr]$Device, [switch]$Manufacturer) {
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

function Format-MsiArgbHexDump([byte[]]$Bytes, [int]$Width = 16) {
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

function Open-MsiArgbDevice {
    [CmdletBinding()]
    param()

    $found = $null

    foreach ($path in Get-MsiArgbHidPaths) {
        $handle = [MsiArgbHid]::CreateFileW(
            $path,
            [uint32]3221225472,   # GENERIC_READ | GENERIC_WRITE
            [uint32]3,            # FILE_SHARE_READ | FILE_SHARE_WRITE
            [IntPtr]::Zero,
            [uint32]3,            # OPEN_EXISTING
            [uint32]0,
            [IntPtr]::Zero
        )

        if ($handle -eq [IntPtr]::Zero -or $handle -eq [IntPtr](-1)) { continue }

        $probe = New-Object byte[] $script:MsiArgbPacketSize
        $probe[0] = $script:MsiArgbReportId

        if ([MsiArgbHid]::HidD_GetFeature($handle, $probe, $script:MsiArgbPacketSize) -and
            $probe[0] -eq $script:MsiArgbReportId) {
            $found = [pscustomobject]@{
                Handle  = $handle
                Path    = $path
                Vendor  = Get-MsiArgbHidString $handle -Manufacturer
                Product = Get-MsiArgbHidString $handle
            }
            break
        }

        [MsiArgbHid]::CloseHandle($handle) | Out-Null
    }

    if (-not $found) {
        throw ("MSI A520M PRO HID device (VID_{0} PID_{1}) not found. Install AMD chipset drivers and check Device Manager." -f `
            $script:MsiArgbVendorHex, $script:MsiArgbProductHex)
    }

    return $found
}

function Close-MsiArgbDevice($Device) {
    if ($null -ne $Device -and $Device.Handle -ne [IntPtr]::Zero) {
        [MsiArgbHid]::CloseHandle($Device.Handle) | Out-Null
    }
}

function Set-MsiArgbZone([byte[]]$Packet, [int]$Offset, [byte]$R, [byte]$G, [byte]$B, [byte]$Flags) {
    $Packet[$Offset]     = 1      # effect = Static
    $Packet[$Offset + 1] = $R
    $Packet[$Offset + 2] = $G
    $Packet[$Offset + 3] = $B
    $Packet[$Offset + 4] = $Flags
    $Packet[$Offset + 5] = $R      # color2
    $Packet[$Offset + 6] = $G
    $Packet[$Offset + 7] = $B
    $Packet[$Offset + 8] = 0x80   # colorFlags: use the custom color
    $Packet[$Offset + 9] = 0
}

function New-MsiArgbPacket {
    [CmdletBinding()]
    param(
        [byte]$R,
        [byte]$G,
        [byte]$B,
        [ValidateRange(0, 10)][int]$Brightness = 5,
        [ValidateRange(1, 200)][int]$LedCount = 100
    )

    # speedAndBrightnessFlags:
    #   bits 0..1 = speed, bits 2..6 = brightness (0..10), bit 7 = write enable.
    # Without bit 7 the controller ignores the zone.
    $flags = [byte]((($Brightness -shl 2) -band 0x7C) -bor 0x80)

    $packet = New-Object byte[] $script:MsiArgbPacketSize
    $packet[0] = $script:MsiArgbReportId

    # JRGB1 (10 bytes)
    Set-MsiArgbZone $packet 1 $R $G $B $flags

    # JPIPE1 / JPIPE2 (10 bytes each)
    Set-MsiArgbZone $packet 11 $R $G $B $flags
    Set-MsiArgbZone $packet 21 $R $G $B $flags

    # JRAINBOW1 (11 bytes) + LED count at offset 41
    Set-MsiArgbZone $packet 31 $R $G $B $flags
    $packet[41] = [byte]$LedCount

    # JRAINBOW2 (11 bytes) + LED count at offset 52
    Set-MsiArgbZone $packet 42 $R $G $B $flags
    $packet[52] = [byte]$LedCount

    # JCORSAIR (12 bytes): effect, color, fan flags, quantity, padding, is_individual
    $packet[53] = 1
    $packet[54] = $R
    $packet[55] = $G
    $packet[56] = $B
    $packet[57] = 0x28
    $packet[58] = 0
    $packet[59] = 0
    $packet[60] = 0
    $packet[61] = 0
    $packet[62] = 0
    $packet[63] = 0

    # JCORSAIR_OUTERLL120 (10 bytes)
    Set-MsiArgbZone $packet 64 $R $G $B $flags

    # ONBOARD + ONBOARD_LED_1..9 (10 zones x 10 bytes, offsets 74..173).
    # On this board the ONBOARD zones act as a master enable for the ARGB output.
    for ($i = 0; $i -lt 10; $i++) {
        Set-MsiArgbZone $packet (74 + $i * 10) $R $G $B $flags
    }

    # JRGB2 (10 bytes)
    Set-MsiArgbZone $packet 174 $R $G $B $flags

    return $packet
}

function Set-MsiArgbColor {
    <#
    .SYNOPSIS
        Apply a static color and brightness to the JRAINBOW1 chain.

    .OUTPUTS
        PSCustomObject with Color, Brightness, LedCount, Flags, Packet,
        Device, Vendor, Product, ReadbackColor, ReadbackFlags.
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

    $r = [Convert]::ToByte($Color.Substring(0, 2), 16)
    $g = [Convert]::ToByte($Color.Substring(2, 2), 16)
    $b = [Convert]::ToByte($Color.Substring(4, 2), 16)

    $packet = New-MsiArgbPacket -R $r -G $g -B $b -Brightness $Brightness -LedCount $LedCount

    $device = Open-MsiArgbDevice

    try {
        $result = [pscustomobject]@{
            Color         = $Color.ToUpper()
            Brightness    = $Brightness
            LedCount      = $LedCount
            Flags         = $packet[5]
            Packet        = $packet
            Device        = $device.Path
            Vendor        = $device.Vendor
            Product       = $device.Product
            ReadbackColor = $null
            ReadbackFlags = $null
        }

        if ($DryRun) { return $result }

        # Read the current settings report first. This also verifies that the
        # device really speaks the Mystic Light protocol before we write.
        $current = New-Object byte[] $script:MsiArgbPacketSize
        $current[0] = $script:MsiArgbReportId
        if (-not [MsiArgbHid]::HidD_GetFeature($device.Handle, $current, $script:MsiArgbPacketSize)) {
            throw "HidD_GetFeature failed (Win32 error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))."
        }
        if ($current[0] -ne $script:MsiArgbReportId) {
            throw ("Unexpected feature report 0x{0:X2} (expected 0x{1:X2}). Refusing to write." -f $current[0], $script:MsiArgbReportId)
        }

        # MSI Center writes the packet twice: preview (save_data = 0), then commit (save_data = 1).
        $packet[184] = 0
        if (-not [MsiArgbHid]::HidD_SetFeature($device.Handle, $packet, $script:MsiArgbPacketSize)) {
            throw "HidD_SetFeature (preview) failed (Win32 error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))."
        }

        Start-Sleep -Milliseconds 120

        $packet[184] = 1
        if (-not [MsiArgbHid]::HidD_SetFeature($device.Handle, $packet, $script:MsiArgbPacketSize)) {
            throw "HidD_SetFeature (commit) failed (Win32 error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))."
        }

        Start-Sleep -Milliseconds 300

        $readback = New-Object byte[] $script:MsiArgbPacketSize
        $readback[0] = $script:MsiArgbReportId
        [MsiArgbHid]::HidD_GetFeature($device.Handle, $readback, $script:MsiArgbPacketSize) | Out-Null

        $result.ReadbackColor = '{0:X2}{1:X2}{2:X2}' -f $readback[32], $readback[33], $readback[34]
        $result.ReadbackFlags = $readback[35]

        return $result
    }
    finally {
        Close-MsiArgbDevice $device
    }
}
