# Free local edit of painted art: darken an elliptical area to near black, keeping bright glowing pixels (eyes, sparks).
#   powershell -File tools\artshade.ps1 -In downloads\art\cover_c_fix1.jpg -Out downloads\art\cover_c_fix2.jpg -Ellipse "1458,544,205,195" [-Keep 0.12]
param([string]$In, [string]$Out, [string]$Ellipse, [double]$Keep = 0.1)
Add-Type -AssemblyName System.Drawing
$cx, $cy, $rx, $ry = $Ellipse.Split(',') | ForEach-Object { [double]$_ }
$bmp = New-Object Drawing.Bitmap ([Drawing.Image]::FromFile((Resolve-Path $In).Path))
for ($y = [int]($cy - $ry); $y -le [int]($cy + $ry); $y++) { for ($x = [int]($cx - $rx); $x -le [int]($cx + $rx); $x++) {
  $d = [Math]::Sqrt([Math]::Pow(($x - $cx) / $rx, 2) + [Math]::Pow(($y - $cy) / $ry, 2))
  if ($d -ge 1) { continue }
  $p = $bmp.GetPixel($x, $y)
  if ($p.R -gt 150 -and $p.B -gt 170) { continue }   # glow stays
  $w = if ($d -lt 0.7) { 1.0 } else { (1 - $d) / 0.3 } # feathered rim
  $f = 1 - $w * (1 - $Keep)
  $bmp.SetPixel($x, $y, [Drawing.Color]::FromArgb([int]($p.R * $f), [int]($p.G * $f), [int]($p.B * $f)))
} }
$enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$ep = New-Object Drawing.Imaging.EncoderParameters 1; $ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]95)
$bmp.Save((Join-Path (Resolve-Path (Split-Path $Out)).Path (Split-Path $Out -Leaf)), $enc, $ep); $bmp.Dispose()
"shaded $Out"
