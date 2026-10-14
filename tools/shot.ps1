# Screenshot of the game window's client area (PrintWindow with PW_RENDERFULLCONTENT, works for DX11 windows).
#   powershell -File tools\shot.ps1 shots\name.png [-Scale 0.5] [-Proc DivinityEngine2]
# Writes the full image and <name>_small.png scaled by -Scale. -Proc picks another window (default: the game).
param([string]$Out = "shots\shot.png", [double]$Scale = 0.5, [string]$Proc = "EoCApp")
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Cap {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
}
"@
$p = Get-Process $Proc -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $p) { Write-Output "no window"; exit 1 }
$h = $p.MainWindowHandle
$r = New-Object Cap+RECT
[void][Cap]::GetClientRect($h, [ref]$r)
$w = $r.R - $r.L; $hh = $r.B - $r.T
$bmp = New-Object System.Drawing.Bitmap $w, $hh
$gfx = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $gfx.GetHdc()
[void][Cap]::PrintWindow($h, $hdc, 3)   # PW_CLIENTONLY | PW_RENDERFULLCONTENT
$gfx.ReleaseHdc($hdc)
# DX swap chains often come back black from PrintWindow; fall back to copying the (visible) screen area.
$dark = $true
foreach ($pt in @(@(0.5,0.5),@(0.25,0.25),@(0.75,0.75),@(0.1,0.9),@(0.9,0.1))) {
  $c = $bmp.GetPixel([int]($w*$pt[0]), [int]($hh*$pt[1]))
  if ($c.R + $c.G + $c.B -gt 15) { $dark = $false }
}
if ($dark) {
  Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Cap2 { [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); }
"@
  # Only when the game is in front: a screen copy would otherwise capture whatever the user has open.
  if ([Cap2]::GetForegroundWindow() -ne $h) { Write-Output "game window not in front: frame skipped"; exit 2 }
  $o = New-Object Cap2+P
  [void][Cap2]::ClientToScreen($h, [ref]$o)
  $gfx.CopyFromScreen($o.X, $o.Y, 0, 0, (New-Object System.Drawing.Size $w, $hh))
}
$dir = Split-Path $Out -Parent
if ($dir) { New-Item -ItemType Directory -Force $dir | Out-Null }
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$sw = [int]($w * $Scale); $sh = [int]($hh * $Scale)
$small = New-Object System.Drawing.Bitmap $sw, $sh
$g2 = [System.Drawing.Graphics]::FromImage($small)
$g2.InterpolationMode = 'HighQualityBicubic'
$g2.DrawImage($bmp, 0, 0, $sw, $sh)
$smallPath = [IO.Path]::ChangeExtension($Out, $null).TrimEnd('.') + "_small.png"
$small.Save($smallPath, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Output "$w x $hh -> $smallPath"
