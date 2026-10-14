# Pop-up windows (dialogs) of a process: list them, capture them, or answer one with a key.
#   powershell -File tools\popup.ps1 [-Proc DivinityEngine2] [-Shot shots\popup] [-Title Warning -Key Enter]
# Lists every visible top-level window of the process except the main one ("title | x y w h").
# -Shot saves each as <Shot>_<n>.png (PrintWindow of that window only, never the screen).
# -Title/-Key: bring the first pop-up whose title contains -Title to the front and press -Key (Enter, Escape, Tab, Space,
#   Left, Right, or a hex virtual-key like 0x4E); keys are sent only while that pop-up is the foreground window.
# -Title/-Click "x,y": click at x,y inside that pop-up (window coords, as in its -Shot image). Exact title match wins.
param([string]$Proc = "DivinityEngine2", [string]$Shot = "", [string]$Title = "", [string]$Key = "", [string]$Click = "")
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class Pop {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, int x, int y, uint d, IntPtr extra);
  public static List<IntPtr> Windows(uint pid) {
    var list = new List<IntPtr>();
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h)) list.Add(h); return true; }, IntPtr.Zero);
    return list;
  }
  public static string Text(IntPtr h) { var s = new StringBuilder(256); GetWindowText(h, s, 256); return s.ToString(); }
}
"@
$p = Get-Process $Proc -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { Write-Output "no process"; exit 1 }
$pops = @([Pop]::Windows([uint32]$p.Id) | Where-Object { $_ -ne $p.MainWindowHandle })
if ($pops.Count -eq 0) { Write-Output "no pop-ups"; exit 0 }
$n = 0
foreach ($h in $pops) {
  $n++
  $r = New-Object Pop+RECT; [void][Pop]::GetWindowRect($h, [ref]$r)
  $w = $r.R - $r.L; $hh = $r.B - $r.T
  Write-Output ("{0} | {1} {2} {3} {4}" -f [Pop]::Text($h), $r.L, $r.T, $w, $hh)
  if ($Shot -and $w -gt 0 -and $hh -gt 0) {
    $bmp = New-Object System.Drawing.Bitmap $w, $hh
    $g = [System.Drawing.Graphics]::FromImage($bmp); $hdc = $g.GetHdc()
    [void][Pop]::PrintWindow($h, $hdc, 2); $g.ReleaseHdc($hdc)
    $out = "${Shot}_$n.png"; $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png); Write-Output "  saved $out"
  }
}
if ($Title -and $Click) {
  $target = $pops | Where-Object { [Pop]::Text($_) -eq $Title } | Select-Object -First 1
  if (-not $target) { $target = $pops | Where-Object { [Pop]::Text($_) -like "*$Title*" } | Select-Object -First 1 }
  if (-not $target) { Write-Output "no pop-up titled '$Title'"; exit 1 }
  $xy = $Click.Split(','); $r = New-Object Pop+RECT; [void][Pop]::GetWindowRect($target, [ref]$r)
  [Pop]::keybd_event(0x12, 0, 0, [IntPtr]::Zero); [Pop]::keybd_event(0x12, 0, 2, [IntPtr]::Zero)
  [void][Pop]::SetForegroundWindow($target); Start-Sleep -Milliseconds 300
  if ([Pop]::GetForegroundWindow() -ne $target) { Write-Output "pop-up not in front: click not sent"; exit 2 }
  [void][Pop]::SetCursorPos($r.L + [int]$xy[0], $r.T + [int]$xy[1]); Start-Sleep -Milliseconds 100
  [Pop]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); [Pop]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero)
  Write-Output "clicked $Click in '$([Pop]::Text($target))'"
}
if ($Title -and $Key) {
  $target = $pops | Where-Object { [Pop]::Text($_) -eq $Title } | Select-Object -First 1
  if (-not $target) { $target = $pops | Where-Object { [Pop]::Text($_) -like "*$Title*" } | Select-Object -First 1 }
  if (-not $target) { Write-Output "no pop-up titled '$Title'"; exit 1 }
  $vk = @{ Enter = 0x0D; Escape = 0x1B; Tab = 0x09; Space = 0x20; Left = 0x25; Right = 0x27 }[$Key]
  if (-not $vk) { $vk = [Convert]::ToInt32($Key, 16) }
  [Pop]::keybd_event(0x12, 0, 0, [IntPtr]::Zero); [Pop]::keybd_event(0x12, 0, 2, [IntPtr]::Zero)  # alt tap: may take foreground
  [void][Pop]::SetForegroundWindow($target); Start-Sleep -Milliseconds 300
  if ([Pop]::GetForegroundWindow() -ne $target) { Write-Output "pop-up not in front: key not sent"; exit 2 }
  [Pop]::keybd_event([byte]$vk, 0, 0, [IntPtr]::Zero); [Pop]::keybd_event([byte]$vk, 0, 2, [IntPtr]::Zero)
  Write-Output "pressed $Key in '$([Pop]::Text($target))'"
}
