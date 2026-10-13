# Combine screenshots into one labelled grid image.
#   powershell -File tools\montage.ps1 -Out shots\sheet.png -Cols 3 -Width 520 file1.png file2.png ...
param([string]$Out = "shots\sheet.png", [int]$Cols = 3, [int]$Width = 520,
      [Parameter(ValueFromRemainingArguments = $true)][string[]]$Files)
Add-Type -AssemblyName System.Drawing
$imgs = $Files | ForEach-Object { [System.Drawing.Image]::FromFile((Resolve-Path $_).Path) }
$h = [int]($Width * $imgs[0].Height / $imgs[0].Width)
$rows = [math]::Ceiling($imgs.Count / $Cols)
$sheet = New-Object System.Drawing.Bitmap ($Width * $Cols), (($h + 22) * $rows)
$g = [System.Drawing.Graphics]::FromImage($sheet)
$g.Clear([System.Drawing.Color]::Black)
$font = New-Object System.Drawing.Font "Arial", 11
for ($i = 0; $i -lt $imgs.Count; $i++) {
  $x = ($i % $Cols) * $Width; $y = [math]::Floor($i / $Cols) * ($h + 22)
  $g.DrawImage($imgs[$i], $x, $y + 22, $Width, $h)
  $g.DrawString([IO.Path]::GetFileNameWithoutExtension($Files[$i]), $font, [System.Drawing.Brushes]::White, $x + 4, $y + 3)
}
$sheet.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$imgs | ForEach-Object { $_.Dispose() }
Write-Output "sheet $Out"
