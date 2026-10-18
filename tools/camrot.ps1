# Rotate the DOS2 camera: a middle-mouse drag across the game window (WinDrive has no middle button).
#   powershell -File tools\camrot.ps1 -Dx 300     (positive – drag right; ~600 px is about a half turn)
# Input goes only to EoCApp in the foreground.
param([int]$Dx = 300, [int]$Steps = 20)
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class CamRot {
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, uint d, IntPtr e);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
}
"@
$p = Get-Process EoCApp -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { Write-Output "no game"; exit 1 }
$h = $p.MainWindowHandle
[CamRot]::SetForegroundWindow($h) | Out-Null; Start-Sleep -Milliseconds 300
if ([CamRot]::GetForegroundWindow() -ne $h) { Write-Output "game not in front"; exit 1 }
$r = New-Object CamRot+RECT; [CamRot]::GetClientRect($h, [ref]$r) | Out-Null
$pt = New-Object CamRot+POINT; $pt.X = [int](($r.R - $r.L) / 2); $pt.Y = [int](($r.B - $r.T) / 2)
[CamRot]::ClientToScreen($h, [ref]$pt) | Out-Null
$x = $pt.X - [int]($Dx / 2)
[CamRot]::SetCursorPos($x, $pt.Y) | Out-Null; Start-Sleep -Milliseconds 50
[CamRot]::mouse_event(0x20, 0, 0, 0, [IntPtr]::Zero)   # middle down
for ($i = 1; $i -le $Steps; $i++) {
  [CamRot]::mouse_event(0x1, [int]($Dx / $Steps), 0, 0, [IntPtr]::Zero)
  Start-Sleep -Milliseconds 15
}
[CamRot]::mouse_event(0x40, 0, 0, 0, [IntPtr]::Zero)   # middle up
Write-Output "rotated $Dx"
