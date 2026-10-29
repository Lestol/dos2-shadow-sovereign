# Prints the game window's client area on screen: "x y width height" (for ffmpeg gdigrab, tools/intest.sh REC lines).
#   powershell -File tools\gamerect.ps1 [-Proc EoCApp]
# Brings the window to the front (a screen recording copies whatever is on top). Exit code 1: no window.
param([string]$Proc = "EoCApp")
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class GR {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
}
"@
$p = Get-Process $Proc -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $p) { Write-Output "no window"; exit 1 }
$h = $p.MainWindowHandle
if ([GR]::IsIconic($h)) { [void][GR]::ShowWindow($h, 9); Start-Sleep -Milliseconds 1500 }
[void][GR]::SetForegroundWindow($h)
$r = New-Object GR+RECT; [void][GR]::GetClientRect($h, [ref]$r)
$o = New-Object GR+P; [void][GR]::ClientToScreen($h, [ref]$o)
# the cursor over the minimap (no hover tooltip there; outside the window the game keeps the last point inside and
# showed the ground tooltip «BLOOD» in the videos); the minimap is cut off every crop
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point ([int]($o.X + ($r.R - $r.L) * 1470 / 1600)), ([int]($o.Y + ($r.B - $r.T) * 130 / 900))
# gdigrab with libx264 wants even sizes
$w = ($r.R - $r.L) - (($r.R - $r.L) % 2); $hh = ($r.B - $r.T) - (($r.B - $r.T) % 2)
Write-Output "$($o.X) $($o.Y) $w $hh"
