# Nexus gallery sheet: icons (src/Icons/<key>.png) at 2x with their English names under them, on the house dark
# background, with a header line.   powershell -File tools\nexusicons.ps1 -List list.txt -Out x.png -Header "..." -Cols 6
# list.txt: one "key<TAB>name" per line.
param([string]$List, [string]$Out, [string]$Header = '', [int]$Cols = 6)
Add-Type -AssemblyName System.Drawing
$rows = Get-Content -Encoding UTF8 $List | Where-Object { $_ } | ForEach-Object { $p = $_.Split("`t"); ,@($p[0], $p[1]) }
$cell = 220; $icon = 128; $top = 110
$W = $Cols * $cell + 40; $H = $top + [Math]::Ceiling($rows.Count / $Cols) * 200 + 30
$bmp = New-Object Drawing.Bitmap $W, $H
$g = [Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'; $g.TextRenderingHint = 'AntiAliasGridFit'
$g.Clear([Drawing.Color]::FromArgb(255, 14, 10, 20))
$fontH = New-Object Drawing.Font 'Palatino Linotype', 44, ([Drawing.FontStyle]::Bold), 'Pixel'
$fontN = New-Object Drawing.Font 'Palatino Linotype', 21, ([Drawing.FontStyle]::Regular), 'Pixel'
$c = New-Object Drawing.StringFormat; $c.Alignment = 'Center'
$g.DrawString($Header, $fontH, (New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 240, 232, 255))), (New-Object Drawing.RectangleF 0, 28, $W, 60), $c)
$g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(200, 181, 125, 255))), [int]($W / 2 - 300), 90, 600, 2)
$root = Split-Path $PSScriptRoot
for ($i = 0; $i -lt $rows.Count; $i++) {
  $x = 20 + ($i % $Cols) * $cell; $y = $top + [Math]::Floor($i / $Cols) * 200
  $img = [Drawing.Image]::FromFile((Join-Path $root "src\Icons\$($rows[$i][0]).png"))
  $g.DrawImage($img, [int]($x + ($cell - $icon) / 2), [int]($y + 8), $icon, $icon)
  $img.Dispose()
  $g.DrawString($rows[$i][1], $fontN, (New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(235, 215, 200, 240))), (New-Object Drawing.RectangleF $x, ($y + 142), $cell, 52), $c)
}
$bmp.Save($Out, [Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
"saved $Out"
