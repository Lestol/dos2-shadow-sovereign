# Screenshot of the game window's client area (PrintWindow with PW_RENDERFULLCONTENT, works for DX11 windows).
#   powershell -File tools\shot.ps1 shots\name.png [-Scale 0.5] [-Proc DivinityEngine2]
# Writes the full image and <name>_small.png scaled by -Scale. -Proc picks another window (default: the game).
# A minimized window is restored first (a minimized window has a zero client area: the frame was silently not written
# and the old file stayed). Exit code: 0 frame written; 1 no window; 2 the game is not in front for a screen copy;
# 3 the window stays minimized / zero size; 4 any other error. On a failure the old frame is deleted (no stale picture).
param([string]$Out = "shots\shot.png", [double]$Scale = 0.5, [string]$Proc = "EoCApp")
$ErrorActionPreference = 'Stop'
$smallPath = [IO.Path]::ChangeExtension($Out, $null).TrimEnd('.') + "_small.png"
function Fail([int]$code, [string]$why) {
  foreach ($f in @($Out, $smallPath)) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
  Write-Output "shot failed: $why"
  exit $code
}
try {
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Cap {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
"@
$p = Get-Process $Proc -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $p) { Fail 1 "no window" }
$h = $p.MainWindowHandle
$r = New-Object Cap+RECT
[void][Cap]::GetClientRect($h, [ref]$r)
if ([Cap]::IsIconic($h) -or ($r.R - $r.L) -le 0 -or ($r.B - $r.T) -le 0) {
  # SW_RESTORE; the game renders again only after it is shown: wait for a real client area, then for a frame
  [void][Cap]::ShowWindow($h, 9)
  [void][Cap]::SetForegroundWindow($h)
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 200
    [void][Cap]::GetClientRect($h, [ref]$r)
    if (-not [Cap]::IsIconic($h) -and ($r.R - $r.L) -gt 0 -and ($r.B - $r.T) -gt 0) { break }
  }
  if ([Cap]::IsIconic($h) -or ($r.R - $r.L) -le 0 -or ($r.B - $r.T) -le 0) { Fail 3 "the window stays minimized (client area $($r.R - $r.L) x $($r.B - $r.T))" }
  Start-Sleep -Milliseconds 1500
  Write-Output "window was minimized: restored"
}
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
  # Only when the game is in front: a screen copy would otherwise capture whatever the user has open.
  if ([Cap]::GetForegroundWindow() -ne $h) { [void][Cap]::SetForegroundWindow($h); Start-Sleep -Milliseconds 600 }
  if ([Cap]::GetForegroundWindow() -ne $h) { Fail 2 "game window not in front: frame skipped" }
  $o = New-Object Cap+P
  [void][Cap]::ClientToScreen($h, [ref]$o)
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
$small.Save($smallPath, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Output "$w x $hh -> $smallPath"
exit 0
} catch {
  Fail 4 ("error: " + $_.Exception.Message)
}
