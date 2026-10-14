# Cast skills on a fresh dummy in front of the host and capture a fast burst of frames right after each cast.
#   powershell -File tools\castshots.ps1 -Skills a,b [-Frames 8] [-Interval 100] [-Out shots\casts.png]
# Dev bridge on, game running, out of combat, game window visible. Self-cast skills (Shout_*) are cast on the host.
param([string[]]$Skills, [int]$Frames = 8, [int]$Interval = 100, [string]$Out = "shots\casts.png")
$od = "$env:USERPROFILE\Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Osiris Data"
$log = "$od\ShadowSovereign_log.txt"
$root = Split-Path $PSScriptRoot
Set-Location $root
$Skills = @($Skills | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Win { [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags); }
"@
$gw = (Get-Process EoCApp | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1).MainWindowHandle
$rc = New-Object Win+RECT; [void][Win]::GetClientRect($gw, [ref]$rc)
$org = New-Object Win+P; [void][Win]::ClientToScreen($gw, [ref]$org)
$dir = Join-Path $root "shots\casts"
New-Item -ItemType Directory -Force $dir | Out-Null

function Run($code, $tag) {
  [IO.File]::WriteAllText("$od\ShadowSovereign_cmd.txt", "lua $code`n")
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt 4000) {
    $last = Get-Content $log -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue
    if ($last -match [regex]::Escape($tag)) { return }
    Start-Sleep -Milliseconds 30
  }
}

# Frames of the game window only (PrintWindow, never the screen: other windows must not end up in the shots),
# cropped around the centre (the camera follows the host), all in this process.
function Burst($name) {
  $w = 560; $hgt = 440
  $cx = [int]($rc.R / 2) - 200; $cy = [int]($rc.B / 2) - 270
  $list = @()
  for ($k = 1; $k -le $Frames; $k++) {
    $full = New-Object Drawing.Bitmap $rc.R, $rc.B
    $g = [Drawing.Graphics]::FromImage($full)
    $hdc = $g.GetHdc(); [void][Win]::PrintWindow($gw, $hdc, 3); $g.ReleaseHdc($hdc); $g.Dispose()
    $b = $full.Clone((New-Object Drawing.Rectangle $cx, $cy, $w, $hgt), $full.PixelFormat); $full.Dispose()
    $list += $b
    Start-Sleep -Milliseconds $Interval
  }
  $paths = @()
  for ($k = 0; $k -lt $list.Count; $k++) {
    $p = Join-Path $dir "${name}_$($k + 1).png"; $list[$k].Save($p); $list[$k].Dispose(); $paths += $p
  }
  return $paths
}

$H = "local h=Osi.CharacterGetHostCharacter()"
$crops = @()
foreach ($s in $Skills) {
  Run "$H local x,y,z=Osi.GetPosition(h) local vx,vy,vz=Osi.FindValidPosition(x+2.5,y,z+0.5,3.0,h) DT=Osi.CharacterCreateAtPosition(vx or x+2.5,vy or y,vz or z,'7212fd4c-a5ec-42ef-b637-9b1d72da5656',0) return 'dummy $s'" "dummy $s"
  Start-Sleep -Milliseconds 1200
  if ($s -eq 'Target_SM_Arise') {  # needs a corpse
    Run "Osi.CharacterDie(DT,0,'Physical','NULL_00000000-0000-0000-0000-000000000000') return 'kill $s'" "kill $s"
    Start-Sleep -Milliseconds 1500
  }
  $tgt = if ($s -like 'Shout_*') { 'h' } elseif ($s -eq 'Target_SM_Sacrifice') { 'Mods.ShadowSovereign.SM.LiveShadows(h)[1]' } else { 'DT' }
  Run "$H Osi.CharacterResetCooldowns(h) Osi.CharacterUseSkill(h,'$s',$tgt,1,1,1) return 'cast $s'" "cast $s"
  $crops += Burst $s
  Start-Sleep -Milliseconds 2500
  Run "if DT then Osi.CharacterDie(DT,0,'Physical','NULL_00000000-0000-0000-0000-000000000000') end Osi.RemoveStatus(Osi.CharacterGetHostCharacter(),'INVISIBLE') return 'clean $s'" "clean $s"
  Start-Sleep -Milliseconds 1500
}
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "montage.ps1") -Out $Out -Cols 4 -Width 300 @crops | Out-Null
Write-Output "sheet $Out ($($crops.Count) frames)"
