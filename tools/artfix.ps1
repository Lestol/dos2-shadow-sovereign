# Local repair of painted art (free part of tools/artgen.js fills):
#   prep:  crop a square around the flaw from downloads/art/<src>.jpg -> downloads/art/fix/<key>_crop.png and a white-on-black
#          mask <key>_mask.png (white = repaint) for flux-pro fill.
#   paste: put the repainted crop downloads/art/fix/<key>_<n>.jpg back into the picture with a feathered edge
#          -> downloads/art/<src>_fix<n>.jpg
#   powershell -File tools\artfix.ps1 prep  -Key hand_cover -Src cover_a -Crop "776,256,768" -Mask "260,300,300,230"
#   powershell -File tools\artfix.ps1 paste -Key hand_cover -Src cover_a -Crop "776,256,768" -N 1
param([string]$Mode, [string]$Key, [string]$Src, [string]$Crop, [string]$Mask = '', [int]$N = 1)
Add-Type -AssemblyName System.Drawing
$Root = Split-Path $PSScriptRoot
$Art = Join-Path $Root 'downloads\art'; $Fix = Join-Path $Art 'fix'; New-Item -ItemType Directory -Force $Fix | Out-Null
$cx, $cy, $cs = $Crop.Split(',') | ForEach-Object { [int]$_ }
$img = [Drawing.Image]::FromFile((Join-Path $Art "$Src.jpg"))
if ($Mode -eq 'prep') {
  $c = New-Object Drawing.Bitmap $cs, $cs; $g = [Drawing.Graphics]::FromImage($c)
  $g.DrawImage($img, (New-Object Drawing.Rectangle 0, 0, $cs, $cs), (New-Object Drawing.Rectangle $cx, $cy, $cs, $cs), 'Pixel'); $g.Dispose()
  $c.Save((Join-Path $Fix "${Key}_crop.png")); $c.Dispose()
  $mx, $my, $mw, $mh = $Mask.Split(',') | ForEach-Object { [int]$_ }
  $m = New-Object Drawing.Bitmap $cs, $cs; $g = [Drawing.Graphics]::FromImage($m); $g.Clear([Drawing.Color]::Black)
  $g.SmoothingMode = 'AntiAlias'; $g.FillEllipse([Drawing.Brushes]::White, $mx, $my, $mw, $mh); $g.Dispose()
  $m.Save((Join-Path $Fix "${Key}_mask.png")); $m.Dispose()
  "prepared $Key"
} else {
  $out = New-Object Drawing.Bitmap $img.Width, $img.Height
  $g = [Drawing.Graphics]::FromImage($out); $g.DrawImage($img, 0, 0, $img.Width, $img.Height)
  $patch = [Drawing.Image]::FromFile((Join-Path $Fix "${Key}_$N.jpg"))
  # Feathered paste: the patch fades out over the outer 18% of the square (the fill keeps those pixels anyway).
  $pb = New-Object Drawing.Bitmap $cs, $cs; $pg = [Drawing.Graphics]::FromImage($pb); $pg.InterpolationMode = 'HighQualityBicubic'
  $pg.DrawImage($patch, 0, 0, $cs, $cs); $pg.Dispose()
  $f = [int]($cs * 0.18)
  for ($y = 0; $y -lt $cs; $y++) { for ($x = 0; $x -lt $cs; $x++) {
    $d = [Math]::Min([Math]::Min($x, $y), [Math]::Min($cs - 1 - $x, $cs - 1 - $y))
    $a = [Math]::Min(1.0, $d / $f)
    if ($a -lt 1.0) { $p = $pb.GetPixel($x, $y); $pb.SetPixel($x, $y, [Drawing.Color]::FromArgb([int](255 * $a), $p.R, $p.G, $p.B)) }
  } }
  $g.DrawImage($pb, $cx, $cy, $cs, $cs); $g.Dispose()
  $enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
  $ep = New-Object Drawing.Imaging.EncoderParameters 1; $ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]95)
  $out.Save((Join-Path $Art "${Src}_fix$N.jpg"), $enc, $ep); $out.Dispose(); $patch.Dispose(); $pb.Dispose()
  "pasted ${Src}_fix$N"
}
$img.Dispose()
