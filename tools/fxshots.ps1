# Visual check of the forged shadow effects in a running game (dev bridge on, out of combat).
#   powershell -File tools\fxshots.ps1 [-Fx SM_FX_Arise,SM_FX_Army] [-Status SM_MARKED] [-Frames 2] [-Out shots\fxall.png]
# Plays each effect on the host (statuses are applied for 6 s and removed), crops the area around the hero
# and puts everything into one labelled grid. Without -Fx/-Status it shows all 17 effects.
param([string[]]$Fx, [string[]]$Status, [int]$Frames = 2, [string]$Out = "shots\fxall.png")
$od = "$env:USERPROFILE\Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Osiris Data"
$root = Split-Path $PSScriptRoot
Set-Location $root
# powershell -File passes "a,b" as one string.
$Fx = @($Fx | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$Status = @($Status | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if ($Fx.Count -eq 0 -and $Status.Count -eq 0) {
  $Fx = (node -e "console.log(require('./tools/fxforge.js').EFFECTS.map(e=>e[0]).join(','))").Split(',') |
    Where-Object { $_ -notmatch 'Shattered|Marked|Command|Fortified|Devotion|Domain|ShadowAura' }
  $Status = @('SM_SHADOW_ELITE','SM_SHATTERED','SM_MARKED','SM_COMMAND','SM_MONARCH_DOMAIN','SM_SHADOW_ARMOR','SM_DEVOTION')
}
function Cmd($t) { [IO.File]::WriteAllText("$od\ShadowSovereign_cmd.txt", $t + "`n") }
Add-Type -AssemblyName System.Drawing
$dir = Join-Path $root "shots\fxshots"
New-Item -ItemType Directory -Force $dir | Out-Null
$crops = @()
function Snap($name) {
  $full = Join-Path $dir "$name.png"
  powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "shot.ps1") $full -Scale 0.2 | Out-Null
  # Hero stands near the screen centre (camera follows); 480x360 around it at 1600x900.
  $src = [Drawing.Image]::FromFile($full)
  $x = [int]($src.Width * 0.35); $y = [int]($src.Height * 0.27)
  $dst = New-Object Drawing.Bitmap 480, 360
  $g = [Drawing.Graphics]::FromImage($dst)
  $g.DrawImage($src, (New-Object Drawing.Rectangle 0, 0, 480, 360), (New-Object Drawing.Rectangle $x, $y, 480, 360), [Drawing.GraphicsUnit]::Pixel)
  $p = Join-Path $dir "${name}_crop.png"; $dst.Save($p); $g.Dispose(); $dst.Dispose(); $src.Dispose()
  $script:crops += $p
}
foreach ($e in $Fx) {
  Cmd "lua local h=Osi.CharacterGetHostCharacter() Osi.PlayEffect(h,'$e','') return 'fx $e'"
  Start-Sleep -Milliseconds 250
  for ($k = 1; $k -le $Frames; $k++) { Snap "$e-$k"; Start-Sleep -Milliseconds 350 }
  Start-Sleep 3
}
foreach ($s in $Status) {
  Cmd "lua local h=Osi.CharacterGetHostCharacter() Osi.ApplyStatus(h,'$s',6.0,1) return 'st $s'"
  Start-Sleep -Milliseconds 1500
  Snap $s
  Cmd "lua local h=Osi.CharacterGetHostCharacter() Osi.RemoveStatus(h,'$s') return 'rm $s'"
  Start-Sleep -Milliseconds 1500
}
$cols = [math]::Max($Frames, 4)
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "montage.ps1") -Out $Out -Cols $cols -Width 300 @crops | Out-Null
Write-Output "montage $Out ($($crops.Count) frames)"
