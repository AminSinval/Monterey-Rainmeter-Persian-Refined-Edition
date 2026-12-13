# QuickLauncher.ps1
# Helper for the "Quick Launcher" widget. Started by QuickLauncher.lua.
#   PickApp    choose a program / file, grab its icon
#   PickIcon   choose a custom icon picture
#   PickBg     choose the background picture
#   AutoIcon   (re)create the icon from the current target (program icon or website favicon)
#   NoIcon     show no icon at all
#   RefreshIcon  after a new target was typed: rebuild the icon, unless "no icon" was chosen
#   Add        create one more launcher widget
#   Delete     delete an extra launcher widget (never the first one)
# Keep this file ASCII-only (Windows PowerShell 5.1 reads BOM-less files as ANSI).

param(
    [Parameter(Mandatory = $true)][string]$Action,
    [Parameter(Mandatory = $true)][string]$Data,
    [Parameter(Mandatory = $true)][string]$Rainmeter,
    [Parameter(Mandatory = $true)][string]$Config,
    [string]$PosX = '',
    [string]$PosY = ''
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$Dir = Split-Path -Parent $Data
$IconSize = 128

# ---------------------------------------------------------------------------
# C# helper: gets the biggest (256 px) system icon of a file, trims the empty
# border and saves it as a square PNG.
# ---------------------------------------------------------------------------
$QlShellSource = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class QlShell
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct SHFILEINFO
    {
        public IntPtr hIcon;
        public int iIcon;
        public uint dwAttributes;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szDisplayName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 80)] public string szTypeName;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr SHGetFileInfo(string pszPath, uint dwFileAttributes, ref SHFILEINFO psfi, uint cbFileInfo, uint uFlags);

    [DllImport("shell32.dll")]
    static extern int SHGetImageList(int iImageList, ref Guid riid, out IImageList ppv);

    [DllImport("user32.dll")]
    static extern bool DestroyIcon(IntPtr hIcon);

    [ComImport, Guid("46EB5926-582E-4017-9FDF-E8998DAA0950"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IImageList
    {
        [PreserveSig] int Add(IntPtr hbmImage, IntPtr hbmMask, ref int pi);
        [PreserveSig] int ReplaceIcon(int i, IntPtr hicon, ref int pi);
        [PreserveSig] int SetOverlayImage(int iImage, int iOverlay);
        [PreserveSig] int Replace(int i, IntPtr hbmImage, IntPtr hbmMask);
        [PreserveSig] int AddMasked(IntPtr hbmImage, int crMask, ref int pi);
        [PreserveSig] int Draw(IntPtr pimldp);
        [PreserveSig] int Remove(int i);
        [PreserveSig] int GetIcon(int i, int flags, ref IntPtr picon);
    }

    static Rectangle AlphaBounds(Bitmap bmp)
    {
        int w = bmp.Width, h = bmp.Height;
        int minX = w, minY = h, maxX = -1, maxY = -1;
        BitmapData d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        try
        {
            byte[] row = new byte[w * 4];
            for (int y = 0; y < h; y++)
            {
                Marshal.Copy(new IntPtr(d.Scan0.ToInt64() + (long)y * d.Stride), row, 0, w * 4);
                for (int x = 0; x < w; x++)
                {
                    if (row[x * 4 + 3] > 8)
                    {
                        if (x < minX) minX = x;
                        if (x > maxX) maxX = x;
                        if (y < minY) minY = y;
                        if (y > maxY) maxY = y;
                    }
                }
            }
        }
        finally { bmp.UnlockBits(d); }
        if (maxX < 0) return Rectangle.Empty;
        return new Rectangle(minX, minY, maxX - minX + 1, maxY - minY + 1);
    }

    public static bool SaveIcon(string path, string outPng, int size)
    {
        try
        {
            SHFILEINFO fi = new SHFILEINFO();
            IntPtr r = SHGetFileInfo(path, 0, ref fi, (uint)Marshal.SizeOf(fi), 0x4000); // SHGFI_SYSICONINDEX
            if (r == IntPtr.Zero) return false;

            Guid iid = new Guid("46EB5926-582E-4017-9FDF-E8998DAA0950");
            IImageList list;
            if (SHGetImageList(4, ref iid, out list) != 0) return false; // SHIL_JUMBO (256 px)

            IntPtr hIcon = IntPtr.Zero;
            if (list.GetIcon(fi.iIcon, 1, ref hIcon) != 0 || hIcon == IntPtr.Zero) return false;

            Bitmap src;
            using (Icon ic = Icon.FromHandle(hIcon)) { src = ic.ToBitmap(); }
            DestroyIcon(hIcon);

            using (src)
            {
                Rectangle box = AlphaBounds(src);
                if (box.Width <= 0 || box.Height <= 0) return false;

                using (Bitmap dst = new Bitmap(size, size, PixelFormat.Format32bppArgb))
                using (Graphics g = Graphics.FromImage(dst))
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.SmoothingMode = SmoothingMode.HighQuality;
                    g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    g.CompositingQuality = CompositingQuality.HighQuality;
                    g.Clear(Color.Transparent);

                    float scale = Math.Min((float)size / box.Width, (float)size / box.Height);
                    int w = (int)Math.Round(box.Width * scale);
                    int h = (int)Math.Round(box.Height * scale);
                    Rectangle target = new Rectangle((size - w) / 2, (size - h) / 2, w, h);
                    g.DrawImage(src, target, box.X, box.Y, box.Width, box.Height, GraphicsUnit.Pixel);
                    dst.Save(outPng, ImageFormat.Png);
                }
            }
            return true;
        }
        catch { return false; }
    }
}
'@

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
function Invoke-Rm([string]$Command) {
    Start-Process -FilePath $Rainmeter -ArgumentList $Command
}

function Update-Widget {
    Invoke-Rm ('!Refresh "{0}"' -f $Config)
}

function Get-DataValue([string]$Key) {
    if (-not (Test-Path -LiteralPath $Data)) { return '' }
    foreach ($l in (Get-Content -LiteralPath $Data -Encoding Unicode)) {
        if ($l -match ('^\s*' + [regex]::Escape($Key) + '\s*=(.*)$')) { return $Matches[1].Trim() }
    }
    return ''
}

# writes / updates "Key=Value" lines in a UTF-16 Variables file (the format Rainmeter uses)
function Set-DataKeys([hashtable]$Pairs) {
    $lines = New-Object System.Collections.ArrayList
    if (Test-Path -LiteralPath $Data) {
        foreach ($l in (Get-Content -LiteralPath $Data -Encoding Unicode)) { [void]$lines.Add([string]$l) }
    }
    if ($lines.Count -eq 0 -or $lines[0].Trim() -ne '[Variables]') { $lines.Insert(0, '[Variables]') }
    foreach ($k in $Pairs.Keys) {
        $found = $false
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match ('^\s*' + [regex]::Escape($k) + '\s*=')) {
                $lines[$i] = $k + '=' + $Pairs[$k]
                $found = $true
                break
            }
        }
        if (-not $found) { [void]$lines.Add($k + '=' + $Pairs[$k]) }
    }
    Set-Content -LiteralPath $Data -Value ([string[]]$lines.ToArray()) -Encoding Unicode
}

function Write-Utf16([string]$File, [string[]]$Lines) {
    Set-Content -LiteralPath $File -Value $Lines -Encoding Unicode
}

function Show-OpenDialog([string]$Title, [string]$Filter, [string]$InitialDir) {
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = $Title
    $dlg.Filter = $Filter
    $dlg.DereferenceLinks = $false   # keep a chosen shortcut (.lnk) as it is, with its arguments
    if ($InitialDir -and (Test-Path -LiteralPath $InitialDir)) { $dlg.InitialDirectory = $InitialDir }
    try {
        if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { return $dlg.FileName }
    }
    finally {
        $dlg.Dispose()
        $owner.Dispose()
    }
    return $null
}

function New-IconName {
    return ('icon_{0}.png' -f (Get-Date -Format 'yyyyMMddHHmmssfff'))
}

function Remove-OldIcons([string]$Keep) {
    Get-ChildItem -LiteralPath $Dir -Filter 'icon_*.png' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne $Keep } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

# draws any image centred into a square transparent PNG
function Save-Square([System.Drawing.Image]$Img, [string]$OutPng) {
    $bmp = New-Object System.Drawing.Bitmap($IconSize, $IconSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.Clear([System.Drawing.Color]::Transparent)
        $scale = [Math]::Min($IconSize / $Img.Width, $IconSize / $Img.Height)
        $w = [int][Math]::Round($Img.Width * $scale)
        $h = [int][Math]::Round($Img.Height * $scale)
        $x = [int][Math]::Floor(($IconSize - $w) / 2)
        $y = [int][Math]::Floor(($IconSize - $h) / 2)
        $g.DrawImage($Img, $x, $y, $w, $h)
        $bmp.Save($OutPng, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $g.Dispose()
        $bmp.Dispose()
    }
}

# icon of a program / file
function New-AppIcon([string]$Path, [string]$OutPng) {
    $ok = $false
    try {
        if (-not ('QlShell' -as [type])) {
            Add-Type -TypeDefinition $QlShellSource -ReferencedAssemblies 'System.Drawing'
        }
        $ok = [QlShell]::SaveIcon($Path, $OutPng, $IconSize)
    }
    catch { $ok = $false }

    if (-not $ok) {
        try {
            $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($Path)
            if ($ico) {
                $bmp = $ico.ToBitmap()
                Save-Square $bmp $OutPng
                $bmp.Dispose()
                $ico.Dispose()
                $ok = $true
            }
        }
        catch { $ok = $false }
    }
    return $ok
}

# icon of a website (its favicon)
function New-WebIcon([string]$Url, [string]$OutPng) {
    try {
        $uri = [Uri]$Url
        if ($uri.Scheme -ne 'http' -and $uri.Scheme -ne 'https') { return $false }
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $tmp = [IO.Path]::GetTempFileName()
        try {
            $src = 'https://www.google.com/s2/favicons?sz=128&domain=' + [Uri]::EscapeDataString($uri.Host)
            Invoke-WebRequest -Uri $src -OutFile $tmp -UseBasicParsing -TimeoutSec 20
            $img = [System.Drawing.Image]::FromFile($tmp)
            try { Save-Square $img $OutPng } finally { $img.Dispose() }
            return $true
        }
        finally {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }
    catch { return $false }
}

# icon from a picture / .ico chosen by the user
function New-CustomIcon([string]$Path, [string]$OutPng) {
    try {
        if ([IO.Path]::GetExtension($Path).ToLower() -eq '.ico') {
            $ico = New-Object System.Drawing.Icon($Path, 256, 256)
            $img = $ico.ToBitmap()
            try { Save-Square $img $OutPng } finally { $img.Dispose(); $ico.Dispose() }
        }
        else {
            $img = [System.Drawing.Image]::FromFile($Path)
            try { Save-Square $img $OutPng } finally { $img.Dispose() }
        }
        return $true
    }
    catch { return $false }
}

# builds the automatic icon for the current target and stores it
# -Respect: keep the "no icon" choice (used when the target changes)
function Set-AutoIcon([bool]$Respect = $false) {
    if ($Respect -and (Get-DataValue 'IconNone') -eq '1') {
        Remove-OldIcons ''
        Set-DataKeys @{ IconFile = ''; IconSet = 0; IconCustom = 0; IconNone = 1 }
        return
    }
    $type = Get-DataValue 'TargetType'
    $target = Get-DataValue 'Target'
    $name = New-IconName
    $out = Join-Path $Dir $name
    $ok = $false
    if ($type -eq 'App' -and $target -ne '') { $ok = New-AppIcon $target $out }
    elseif ($type -eq 'Web' -and $target -ne '') { $ok = New-WebIcon $target $out }

    if ($ok) {
        Remove-OldIcons $name
        Set-DataKeys @{ IconFile = $name; IconSet = 1; IconCustom = 0; IconNone = 0 }
    }
    else {
        Remove-OldIcons ''
        Set-DataKeys @{ IconFile = ''; IconSet = 0; IconCustom = 0; IconNone = 0 }
    }
}

# ---------------------------------------------------------------------------
# actions
# ---------------------------------------------------------------------------
try {
    switch ($Action) {

        'PickApp' {
            $file = Show-OpenDialog 'Choose a program or file' 'Programs and shortcuts|*.exe;*.lnk;*.bat;*.cmd;*.url;*.msc|All files (*.*)|*.*' ([Environment]::GetFolderPath('ProgramFiles'))
            if (-not $file) { return }
            Set-DataKeys @{
                Target     = $file
                TargetType = 'App'
                TargetName = [IO.Path]::GetFileNameWithoutExtension($file)
                HasTarget  = 1
            }
            Set-AutoIcon $true
            Update-Widget
        }

        'PickIcon' {
            $file = Show-OpenDialog 'Choose an icon picture' 'Pictures and icons|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.ico|All files (*.*)|*.*' ([Environment]::GetFolderPath('MyPictures'))
            if (-not $file) { return }
            $name = New-IconName
            if (New-CustomIcon $file (Join-Path $Dir $name)) {
                Remove-OldIcons $name
                Set-DataKeys @{ IconFile = $name; IconSet = 1; IconCustom = 1; IconNone = 0 }
            }
            Update-Widget
        }

        'PickBg' {
            $file = Show-OpenDialog 'Choose a background picture' 'Images (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.bmp;*.gif|All files (*.*)|*.*' ([Environment]::GetFolderPath('MyPictures'))
            if (-not $file) { return }
            Set-DataKeys @{ BackgroundImage = $file; BgSet = 1 }
            Update-Widget
        }

        'AutoIcon' {
            Set-AutoIcon
            Update-Widget
        }

        'RefreshIcon' {
            Set-AutoIcon $true
            Update-Widget
        }

        'NoIcon' {
            Remove-OldIcons ''
            Set-DataKeys @{ IconFile = ''; IconSet = 0; IconCustom = 0; IconNone = 1 }
            Update-Widget
        }

        'Add' {
            if ((Split-Path -Leaf $Dir) -eq 'Quick Launcher') {
                $root = $Dir
                $baseCfg = $Config
            }
            else {
                $root = Split-Path -Parent $Dir
                $baseCfg = Split-Path -Parent $Config
            }

            $n = 2
            while (Test-Path -LiteralPath (Join-Path $root ('Launcher ' + $n))) { $n++ }
            $newDir = Join-Path $root ('Launcher ' + $n)
            $newCfg = $baseCfg + '\Launcher ' + $n
            New-Item -ItemType Directory -Path $newDir | Out-Null

            # the new launcher only points at the shared files, so updates to the first one apply to all
            $inc = '#SKINSPATH#' + $baseCfg
            Write-Utf16 (Join-Path $newDir 'Small.ini') @('[Variables]', ('@Include=' + $inc + '\Small.ini'))
            Write-Utf16 (Join-Path $newDir 'Settings.ini') @('[Variables]', ('@Include=' + $inc + '\Settings.ini'))
            Write-Utf16 (Join-Path $newDir 'Data.inc') @(
                '[Variables]', 'Target=', 'TargetType=None', 'TargetName=', 'HasTarget=0',
                'IconFile=', 'IconSet=0', 'IconCustom=0', 'IconNone=0', 'BackgroundImage=', 'BgSet=0'
            )

            # Rainmeter has to rescan the Skins folder before it knows the new launcher
            Invoke-Rm '!RefreshApp'
            Start-Sleep -Seconds 4
            Invoke-Rm ('[!ActivateConfig "{0}" "Settings.ini"]' -f $newCfg)
            if ($PosX -match '^-?\d+$' -and $PosY -match '^-?\d+$') {
                Start-Sleep -Milliseconds 1200
                Invoke-Rm ('[!Move "{0}" "{1}" "{2}"]' -f ([int]$PosX + 120), $PosY, $newCfg)
            }
        }

        'Delete' {
            # only the extra launchers (folders named "Launcher N") can be deleted
            if ((Split-Path -Leaf $Dir) -notmatch '^Launcher \d+$') { return }
            Invoke-Rm ('!DeactivateConfig "{0}"' -f $Config)
            Start-Sleep -Seconds 2
            Remove-Item -LiteralPath $Dir -Recurse -Force
            Invoke-Rm '!RefreshApp'
        }
    }
}
catch {
    try { Add-Content -LiteralPath (Join-Path $Dir 'error.log') -Value ((Get-Date -Format 's') + '  ' + $Action + '  ' + $_.Exception.Message) } catch { }
}
