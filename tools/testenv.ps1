# Test environment for the game: windowed 1600x900 + dev bridge (on), or back to the user's setup (off).
#   powershell -File tools\testenv.ps1 on|off
param([ValidateSet('on', 'off')][string]$Mode = 'on')
$d = "$env:USERPROFILE\Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition"
$gs = "$d\graphicSettings.lsx"
$dev = "$d\Osiris Data\ShadowSovereign_dev.txt"
$backup = Join-Path (Split-Path $PSScriptRoot) "backups\20261013-0314\graphicSettings.lsx"
if ($Mode -eq 'on') {
  $x = [IO.File]::ReadAllText($gs)
  foreach ($kv in @(@('Fullscreen', 0), @('FakeFullscreenEnabled', 0), @('ScreenWidth', 1600), @('ScreenHeight', 900))) {
    $x = [regex]::Replace($x, "(value=""$($kv[0])"" type=""22"" />\s*<attribute id=""Type"" value=""0"" type=""5"" />\s*<attribute id=""Value"" value="")\d+", "`${1}$($kv[1])")
  }
  [IO.File]::WriteAllText($gs, $x)
  [IO.File]::WriteAllText($dev, "on")
} else {
  Copy-Item -LiteralPath $backup -Destination $gs -Force
  if (Test-Path -LiteralPath $dev) { [IO.File]::Delete($dev) }
}
# Character outlines (red enemies, green allies) on frames and recordings: the profile options
# <Combat|Tactical|Arena>CharacterHighlightMode in PlayerProfiles\SMTest\config.lsx (in game: Options > Controls,
# character highlight; 0 = off, SMTest had Combat 2, Tactical 2, Arena 1, Peace 0). Off for the test env, the old
# values kept in backups\smtest_highlight.txt and put back by "off". Only the test profile SMTest is touched.
$cfg = "$d\PlayerProfiles\SMTest\config.lsx"
$keep = Join-Path (Split-Path $PSScriptRoot) "backups\smtest_highlight.txt"
$keys = 'CombatCharacterHighlightMode', 'TacticalCharacterHighlightMode', 'ArenaCharacterHighlightMode'
function HighlightRx($k) { "(value=""$k"" type=""22"" />\s*<attribute id=""Type"" value=""0"" type=""5"" />\s*<attribute id=""Value"" value="")(\d+)" }
if (Test-Path -LiteralPath $cfg) {
  $c = [IO.File]::ReadAllText($cfg)
  if ($Mode -eq 'on') {
    if (-not (Test-Path -LiteralPath $keep)) {
      $old = foreach ($k in $keys) { $m = [regex]::Match($c, (HighlightRx $k)); if ($m.Success) { "$k=$($m.Groups[2].Value)" } }
      [IO.File]::WriteAllLines($keep, [string[]]$old)
    }
    foreach ($k in $keys) { $c = [regex]::Replace($c, (HighlightRx $k), '${1}0') }
    [IO.File]::WriteAllText($cfg, $c)
  } elseif (Test-Path -LiteralPath $keep) {
    foreach ($line in [IO.File]::ReadAllLines($keep)) { $k, $v = $line -split '=', 2; $c = [regex]::Replace($c, (HighlightRx $k), "`${1}$v") }
    [IO.File]::WriteAllText($cfg, $c)
    Remove-Item -LiteralPath $keep -Force
  }
}
Write-Output "testenv $Mode"
