# Preview any effects (vanilla or ours) at a point in front of the host and put the frames into one labelled sheet.
#   powershell -File tools\fxpreview.ps1 -Fx a,b,c [-Delays 300,900,1800] [-Out shots\fxprev.png] [-OnHost]
# Dev bridge on, game running, out of combat. -OnHost plays on the character (status/aura-like effects).
param([string[]]$Fx, [int[]]$Delays = @(300, 900, 1800), [string]$Out = "shots\fxprev.png", [switch]$OnHost, [int]$Gap = 3500)
$od = "$env:USERPROFILE\Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Osiris Data"
$root = Split-Path $PSScriptRoot
Set-Location $root
$Fx = @($Fx | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$Delays = @($Delays | ForEach-Object { "$_" -split ',' } | Where-Object { $_ } | ForEach-Object { [int]$_ })
function Cmd($t) { [IO.File]::WriteAllText("$od\ShadowSovereign_cmd.txt", $t + "`n") }
Add-Type -AssemblyName System.Drawing
$dir = Join-Path $root "shots\fxprev"
New-Item -ItemType Directory -Force $dir | Out-Null
$crops = @()
foreach ($e in $Fx) {
  $short = ($e -replace '^RS3_FX_', '') -replace '[^A-Za-z0-9_]', ''
  if ($OnHost) {
    Cmd "lua local h=Osi.CharacterGetHostCharacter() Osi.PlayEffect(h,'$e','') return 'fx $e'"
  } else {
    Cmd "lua local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) Osi.PlayEffectAtPosition('$e',x+2.0,y,z+1.0) return 'fx $e'"
  }
  # The bridge polls the command file every second: wait until it has run the command, then time the frames from there.
  $log = "$od\ShadowSovereign_log.txt"
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt 3000) {
    $last = Get-Content $log -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue
    if ($last -match [regex]::Escape("fx $e")) { break }
    Start-Sleep -Milliseconds 40
  }
  $t = 0
  foreach ($d in $Delays) {
    Start-Sleep -Milliseconds ([math]::Max(0, $d - $t)); $t = $d
    $full = Join-Path $dir "$short-$d.png"
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "shot.ps1") $full -Scale 1 | Out-Null
    $src = [Drawing.Image]::FromFile($full)
    $w = 520; $hgt = 420
    $x = [int]($src.Width / 2 - 160); $y = [int]($src.Height / 2 - 260)
    $dst = New-Object Drawing.Bitmap $w, $hgt
    $g = [Drawing.Graphics]::FromImage($dst)
    $g.DrawImage($src, (New-Object Drawing.Rectangle 0, 0, $w, $hgt), (New-Object Drawing.Rectangle $x, $y, $w, $hgt), [Drawing.GraphicsUnit]::Pixel)
    $p = Join-Path $dir "${short}_${d}ms.png"; $dst.Save($p); $g.Dispose(); $dst.Dispose(); $src.Dispose()
    $crops += $p
  }
  Start-Sleep -Milliseconds $Gap
}
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "montage.ps1") -Out $Out -Cols $Delays.Count -Width 340 @crops | Out-Null
Write-Output "sheet $Out ($($crops.Count) frames)"
