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
Write-Output "testenv $Mode"
