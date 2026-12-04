<#
.SYNOPSIS
    Small GUI for the ARGB fans on an MSI A520M PRO (MS-7D14).

.DESCRIPTION
    Pick a color, drag the brightness slider, press Apply.
    Uses the same HID layer as set-fans.ps1 (lib/MsiArgb.ps1).
    The last used settings are stored in %APPDATA%\MsiArgbFans\settings.json.
#>

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\lib\MsiArgb.ps1"

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[System.Windows.Forms.Application]::EnableVisualStyles()

$settingsPath = Join-Path $env:APPDATA 'MsiArgbFans\settings.json'

$state = @{
    Color      = 'D735E0'
    Brightness = 5
    LedCount   = 100
}

if (Test-Path -LiteralPath $settingsPath) {
    try {
        $saved = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json

        if ($saved.Color -match '^[0-9A-Fa-f]{6}$') { $state.Color = $saved.Color.ToUpper() }
        if ($saved.Brightness -ge 0 -and $saved.Brightness -le 10) { $state.Brightness = [int]$saved.Brightness }
        if ($saved.LedCount -ge 1 -and $saved.LedCount -le 200) { $state.LedCount = [int]$saved.LedCount }
    }
    catch {
        # Broken settings file: fall back to defaults.
    }
}

function ConvertTo-MsiColor([string]$Hex) {
    return [Drawing.Color]::FromArgb(
        [Convert]::ToInt32($Hex.Substring(0, 2), 16),
        [Convert]::ToInt32($Hex.Substring(2, 2), 16),
        [Convert]::ToInt32($Hex.Substring(4, 2), 16)
    )
}

function Get-MsiContrastColor([Drawing.Color]$Color) {
    $luma = 0.299 * $Color.R + 0.587 * $Color.G + 0.114 * $Color.B
    if ($luma -gt 140) { return [Drawing.Color]::Black }
    return [Drawing.Color]::White
}

$script:currentHex = $state.Color

try {
    $form = New-Object Windows.Forms.Form
    $form.Text            = 'MSI A520M PRO - ARGB fans'
    $form.ClientSize      = New-Object Drawing.Size(420, 272)
    $form.FormBorderStyle = 'FixedSingle'
    $form.MaximizeBox     = $false
    $form.StartPosition   = 'CenterScreen'
    $form.Font            = New-Object Drawing.Font('Segoe UI', 9)

    $lblColor = New-Object Windows.Forms.Label
    $lblColor.Text     = 'Color'
    $lblColor.Location = New-Object Drawing.Point(16, 16)
    $lblColor.AutoSize = $true

    $btnColor = New-Object Windows.Forms.Button
    $btnColor.Location  = New-Object Drawing.Point(16, 38)
    $btnColor.Size      = New-Object Drawing.Size(140, 38)
    $btnColor.FlatStyle = 'Flat'
    $btnColor.BackColor = ConvertTo-MsiColor $script:currentHex
    $btnColor.ForeColor = Get-MsiContrastColor $btnColor.BackColor
    $btnColor.Text      = '#' + $script:currentHex
    $btnColor.Cursor    = [Windows.Forms.Cursors]::Hand

    $lblBrightness = New-Object Windows.Forms.Label
    $lblBrightness.Text     = 'Brightness'
    $lblBrightness.Location = New-Object Drawing.Point(180, 16)
    $lblBrightness.AutoSize = $true

    $track = New-Object Windows.Forms.TrackBar
    $track.Location       = New-Object Drawing.Point(176, 34)
    $track.Size           = New-Object Drawing.Size(228, 45)
    $track.Minimum        = 0
    $track.Maximum        = 10
    $track.TickFrequency  = 1
    $track.SmallChange    = 1
    $track.LargeChange    = 1
    $track.Value          = [int]$state.Brightness

    $lblBrightValue = New-Object Windows.Forms.Label
    $lblBrightValue.Text      = "$($track.Value) / 10"
    $lblBrightValue.Location  = New-Object Drawing.Point(180, 78)
    $lblBrightValue.AutoSize  = $true
    $lblBrightValue.ForeColor = [Drawing.Color]::DimGray

    $lblLeds = New-Object Windows.Forms.Label
    $lblLeds.Text     = 'LEDs in chain'
    $lblLeds.Location = New-Object Drawing.Point(16, 96)
    $lblLeds.AutoSize = $true

    $numLeds = New-Object Windows.Forms.NumericUpDown
    $numLeds.Location = New-Object Drawing.Point(16, 118)
    $numLeds.Size     = New-Object Drawing.Size(80, 24)
    $numLeds.Minimum  = 1
    $numLeds.Maximum  = 200
    $numLeds.Value    = [decimal]$state.LedCount

    $lblLedsHint = New-Object Windows.Forms.Label
    $lblLedsHint.Text      = '100 is safe: 3 fans x 6 LEDs = 18'
    $lblLedsHint.Location  = New-Object Drawing.Point(104, 122)
    $lblLedsHint.AutoSize  = $true
    $lblLedsHint.ForeColor = [Drawing.Color]::DimGray

    $btnApply = New-Object Windows.Forms.Button
    $btnApply.Text     = 'Apply'
    $btnApply.Location = New-Object Drawing.Point(196, 164)
    $btnApply.Size     = New-Object Drawing.Size(104, 34)

    $btnClose = New-Object Windows.Forms.Button
    $btnClose.Text         = 'Close'
    $btnClose.Location     = New-Object Drawing.Point(310, 164)
    $btnClose.Size         = New-Object Drawing.Size(94, 34)
    $btnClose.DialogResult = [Windows.Forms.DialogResult]::Cancel

    $lblStatus = New-Object Windows.Forms.Label
    $lblStatus.Location  = New-Object Drawing.Point(16, 210)
    $lblStatus.Size      = New-Object Drawing.Size(388, 46)
    $lblStatus.AutoSize  = $false
    $lblStatus.ForeColor = [Drawing.Color]::DimGray

    $form.Controls.AddRange(@($lblColor, $btnColor, $lblBrightness, $track,
        $lblBrightValue, $lblLeds, $numLeds, $lblLedsHint,
        $btnApply, $btnClose, $lblStatus))

    $form.AcceptButton = $btnApply
    $form.CancelButton = $btnClose

    $track.Add_ValueChanged({
        $lblBrightValue.Text = "$($track.Value) / 10"
    })

    $btnColor.Add_Click({
        $dialog = New-Object Windows.Forms.ColorDialog
        $dialog.FullOpen = $true
        $dialog.Color    = ConvertTo-MsiColor $script:currentHex

        if ($dialog.ShowDialog($form) -eq [Windows.Forms.DialogResult]::OK) {
            $script:currentHex = '{0:X2}{1:X2}{2:X2}' -f $dialog.Color.R, $dialog.Color.G, $dialog.Color.B
            $btnColor.BackColor = $dialog.Color
            $btnColor.ForeColor = Get-MsiContrastColor $dialog.Color
            $btnColor.Text      = '#' + $script:currentHex
            $lblStatus.Text     = ''
        }

        $dialog.Dispose()
    })

    $btnApply.Add_Click({
        $btnApply.Enabled = $false
        $lblStatus.ForeColor = [Drawing.Color]::DimGray
        $lblStatus.Text = 'Applying...'
        $form.Refresh()

        try {
            $hex = $script:currentHex

            $result = Set-MsiArgbColor -Color $hex -Brightness $track.Value -LedCount ([int]$numLeds.Value)

            $state.Color      = $hex
            $state.Brightness = $track.Value
            $state.LedCount   = [int]$numLeds.Value

            $settingsDir = Split-Path -Parent $settingsPath
            if (-not (Test-Path -LiteralPath $settingsDir)) {
                New-Item -ItemType Directory -Path $settingsDir -Force | Out-Null
            }
            $state | ConvertTo-Json | Set-Content -LiteralPath $settingsPath -Encoding UTF8

            $lblStatus.ForeColor = [Drawing.Color]::FromArgb(0, 120, 0)
            $lblStatus.Text = ("OK: #{0}, brightness {1}/10, {2} LEDs" -f $hex, $track.Value, $numLeds.Value)
        }
        catch {
            $lblStatus.ForeColor = [Drawing.Color]::Firebrick
            $lblStatus.Text = $_.Exception.Message
        }
        finally {
            $btnApply.Enabled = $true
        }
    })

    $btnClose.Add_Click({
        $form.Close()
    })

    [void]$form.ShowDialog()
}
catch {
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'MSI ARGB fans',
        [Windows.Forms.MessageBoxButtons]::OK, [Windows.Forms.MessageBoxIcon]::Error)
    exit 1
}
finally {
    if ($form) { $form.Dispose() }
}
