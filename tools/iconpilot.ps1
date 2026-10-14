param([string]$Dir)
Add-Type -AssemblyName System.Drawing
function Resize($src, $size) {
  $b = New-Object Drawing.Bitmap $size, $size
  $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode='HighQuality'
  # crop the central 90% (fal pictures have empty margins), keep it square
  $c = [int]($src.Width * 0.05); $s = $src.Width - 2 * $c
  $g.DrawImage($src, (New-Object Drawing.Rectangle 0, 0, $size, $size), (New-Object Drawing.Rectangle $c, $c, $s, $s), 'Pixel')
  $g.Dispose(); return $b
}
foreach ($k in 'arise','army','grip') {
  $van = [Drawing.Bitmap]::FromFile("$Dir\${k}_vanilla.png")
  foreach ($v in 1,2) {
    $src = [Drawing.Bitmap]::FromFile("$Dir\${k}_$v.jpg")
    $ic = Resize $src 64
    for ($y=0; $y -lt 64; $y++) { for ($x=0; $x -lt 64; $x++) {
      $a = $van.GetPixel($x,$y).A; $p = $ic.GetPixel($x,$y)
      $ic.SetPixel($x,$y,[Drawing.Color]::FromArgb($a,$p.R,$p.G,$p.B)) } }
    $ic.Save("$Dir\${k}_${v}_icon.png"); $src.Dispose(); $ic.Dispose()
  }
  $van.Dispose()
}
# sheet: rows = skills; columns: vanilla, ours v1, ours v2 — each at x2 (128) on dark game-like background
$sheet = New-Object Drawing.Bitmap (3*150+10), (3*150+40)
$g = [Drawing.Graphics]::FromImage($sheet); $g.Clear([Drawing.Color]::FromArgb(255,28,24,30)); $g.InterpolationMode='NearestNeighbor'
$f = New-Object Drawing.Font 'Arial', 11
$hdr = 'vanilla','ours 1','ours 2'
for ($c=0;$c -lt 3;$c++){ $g.DrawString($hdr[$c], $f, [Drawing.Brushes]::White, 20+$c*150, 8) }
$r=0
foreach ($k in 'arise','army','grip') {
  $files = "$Dir\${k}_vanilla.png","$Dir\${k}_1_icon.png","$Dir\${k}_2_icon.png"
  for ($c=0;$c -lt 3;$c++){ $im=[Drawing.Bitmap]::FromFile($files[$c]); $g.DrawImage($im, 15+$c*150, 35+$r*150, 128, 128); $im.Dispose() }
  $r++
}
$sheet.Save("$Dir\pilot_sheet.png"); "ok"
