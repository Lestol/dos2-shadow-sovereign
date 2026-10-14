# Nexus page images in the author's house style (same layout for every future mod): a game frame without the HUD,
# scaled to 1920x1080, darkened toward the bottom, the mod title in large serif capitals with a violet glow, a subtitle
# and "by DaeronAira" in the corner.
#   powershell -File tools\nexusart.ps1 -Src shots\nx_army.png -Out downloads\nexus\cover.png -Title "SHADOW SOVEREIGN" -Sub "..."
#   -Crop "x,y,w,h" picks the part of the frame (default: the frame without the bottom HUD bar and the minimap column).
#   -NoText: just the cropped, scaled frame (gallery shots).
param([string]$Src, [string]$Out, [string]$Title = '', [string]$Sub = '', [string]$Crop = '110,60,1220,686',
      [switch]$NoText, [string]$Accent = '181,125,255')
Add-Type -AssemblyName System.Drawing
$W = 1920; $H = 1080
$c = $Crop.Split(',') | ForEach-Object { [int]$_ }
$a = $Accent.Split(',') | ForEach-Object { [int]$_ }
$frame = [Drawing.Image]::FromFile((Resolve-Path $Src))
$bmp = New-Object Drawing.Bitmap $W, $H
$g = [Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
$g.DrawImage($frame, (New-Object Drawing.Rectangle 0, 0, $W, $H), (New-Object Drawing.Rectangle $c[0], $c[1], $c[2], $c[3]), 'Pixel')
if (-not $NoText) {
  # Bottom darkening and a thin accent line above the title block.
  $rect = New-Object Drawing.Rectangle 0, 560, $W, 520
  $grad = New-Object Drawing.Drawing2D.LinearGradientBrush $rect, ([Drawing.Color]::FromArgb(0, 8, 4, 14)), ([Drawing.Color]::FromArgb(235, 8, 4, 14)), 90
  $grad.WrapMode = 'TileFlipXY'  # no seam line at the gradient's top edge
  $g.FillRectangle($grad, 0, 561, $W, 519)
  $fontT = New-Object Drawing.Font 'Palatino Linotype', 104, ([Drawing.FontStyle]::Bold), 'Pixel'
  $fontS = New-Object Drawing.Font 'Palatino Linotype', 40, ([Drawing.FontStyle]::Italic), 'Pixel'
  $fontA = New-Object Drawing.Font 'Palatino Linotype', 30, ([Drawing.FontStyle]::Regular), 'Pixel'
  $fmt = New-Object Drawing.StringFormat; $fmt.Alignment = 'Center'
  $tsize = $g.MeasureString($Title, $fontT)
  $ty = 820
  # Glow: the title drawn wide and faint in the accent colour, then sharp on top.
  $path = New-Object Drawing.Drawing2D.GraphicsPath
  $path.AddString($Title, $fontT.FontFamily, [int]$fontT.Style, $fontT.Size, (New-Object Drawing.RectangleF 0, $ty, $W, 140), $fmt)
  foreach ($wd in 28, 18, 10) {
    $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(40, $a[0], $a[1], $a[2])), $wd
    $pen.LineJoin = 'Round'; $g.DrawPath($pen, $path)
  }
  $g.FillPath((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 245, 238, 255))), $path)
  $lineW = [Math]::Min($tsize.Width, 1100)
  $g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(200, $a[0], $a[1], $a[2]))), [int](($W - $lineW) / 2), $ty - 14, [int]$lineW, 3)
  $g.DrawString($Sub, $fontS, (New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(230, 215, 200, 240))), (New-Object Drawing.RectangleF 0, ($ty + 140), $W, 60), $fmt)
  $fr = New-Object Drawing.StringFormat; $fr.Alignment = 'Far'
  $g.DrawString('by DaeronAira', $fontA, (New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(200, 225, 215, 245))), (New-Object Drawing.RectangleF 0, 1030, ($W - 36), 44), $fr)
}
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$bmp.Save($Out, [Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose(); $frame.Dispose()
"saved $Out"
