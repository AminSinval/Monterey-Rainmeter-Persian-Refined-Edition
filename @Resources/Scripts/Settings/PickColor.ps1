# PickColor.ps1 - opens the Windows colour panel and saves the chosen colour as a Monterey theme variable
# Usage: PickColor.ps1 <VariableName> <VariableFile> <Rainmeter.exe> <CurrentColour>
# Keep this file ASCII-only (Windows PowerShell 5.1 reads BOM-less files as ANSI).
param(
    [string]$VarName,
    [string]$VarFile,
    [string]$Rainmeter,
    [string]$Current
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# Accepts "rrggbb", "rrggbbaa" or "r,g,b[,a]"; returns $null when it cannot be read
function ConvertTo-ColourObject([string]$text) {
    $t = ('' + $text).Trim().TrimStart('#')
    if ($t -match '^([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})?$') {
        return [System.Drawing.Color]::FromArgb(
            [Convert]::ToInt32($Matches[1], 16),
            [Convert]::ToInt32($Matches[2], 16),
            [Convert]::ToInt32($Matches[3], 16))
    }
    if ($t -match '^(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})') {
        $r = [Math]::Min(255, [int]$Matches[1])
        $g = [Math]::Min(255, [int]$Matches[2])
        $b = [Math]::Min(255, [int]$Matches[3])
        return [System.Drawing.Color]::FromArgb($r, $g, $b)
    }
    return $null
}

$owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
$dlg = New-Object System.Windows.Forms.ColorDialog
$dlg.AnyColor = $true
$dlg.FullOpen = $true

$start = ConvertTo-ColourObject $Current
if ($start -ne $null) { $dlg.Color = $start }

if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
    $hex = '{0:x2}{1:x2}{2:x2}' -f $dlg.Color.R, $dlg.Color.G, $dlg.Color.B
    $cmd = "[!WriteKeyValue Variables `"$VarName`" `"$hex`" `"$VarFile`"][!RefreshGroup Monterey]"
    Start-Process -FilePath $Rainmeter -ArgumentList $cmd
}
$owner.Dispose()
