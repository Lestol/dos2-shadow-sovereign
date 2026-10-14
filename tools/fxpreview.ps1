# Preview effects at a point in front of the host and put the frames into one labelled sheet.
#   powershell -File tools\fxpreview.ps1 -Fx a,b,c [-Frames 2] [-Out shots\fxprev.png]
# Dev bridge on, game running, out of combat. Vanilla effects played by name mostly do not render (no EffectBank
# resource): forge them first with FX_PREVIEW=... node tools/build.js and preview SM_FX_P_<i>. Each effect runs as a
# loop effect (PlayLoopEffectAtPosition) while the frames are taken, so short bursts are not missed.
param([string[]]$Fx, [int]$Frames = 2, [string]$Out = "shots\fxprev.png", [int]$Lead = 900, [int]$Step = 400)
$od = "$env:USERPROFILE\Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Osiris Data"
$log = "$od\ShadowSovereign_log.txt"
$root = Split-Path $PSScriptRoot
Set-Location $root
$Fx = @($Fx | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
Add-Type -AssemblyName System.Drawing
$dir = Join-Path $root "shots\fxprev"
New-Item -ItemType Directory -Force $dir | Out-Null

# Send a bridge command and wait until the bridge has run it (its answer starts with $tag).
function Run($code, $tag) {
  [IO.File]::WriteAllText("$od\ShadowSovereign_cmd.txt", "lua $code`n")
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt 4000) {
    $last = Get-Content $log -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue
    if ($last -match [regex]::Escape($tag)) { return $last }
    Start-Sleep -Milliseconds 50
  }
  return "(timeout)"
}

$crops = @()
foreach ($e in $Fx) {
  $short = ($e -replace '^RS3_FX_', '') -replace '[^A-Za-z0-9_]', ''
  $r = Run "local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) LOOPH=Osi.PlayLoopEffectAtPosition('$e',x+2.0,y,z+1.0) return 'fxon $e '..tostring(LOOPH)" "fxon $e"
  Start-Sleep -Milliseconds $Lead
  for ($k = 1; $k -le $Frames; $k++) {
    $full = Join-Path $dir "$short-$k.png"
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "shot.ps1") $full -Scale 1 | Out-Null
    $src = [Drawing.Image]::FromFile($full)
    $w = 520; $hgt = 420
    $x = [int]($src.Width / 2 - 160); $y = [int]($src.Height / 2 - 260)
    $dst = New-Object Drawing.Bitmap $w, $hgt
    $g = [Drawing.Graphics]::FromImage($dst)
    $g.DrawImage($src, (New-Object Drawing.Rectangle 0, 0, $w, $hgt), (New-Object Drawing.Rectangle $x, $y, $w, $hgt), [Drawing.GraphicsUnit]::Pixel)
    $p = Join-Path $dir "${short}_$k.png"; $dst.Save($p); $g.Dispose(); $dst.Dispose(); $src.Dispose()
    $crops += $p
    Start-Sleep -Milliseconds $Step
  }
  Run "if LOOPH then Osi.StopLoopEffect(LOOPH) end LOOPH=nil return 'fxoff $e'" "fxoff $e" | Out-Null
  Start-Sleep -Milliseconds 800
}
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "montage.ps1") -Out $Out -Cols ([math]::Max($Frames, 2) * 2) -Width 300 @crops | Out-Null
Write-Output "sheet $Out ($($crops.Count) frames)"
