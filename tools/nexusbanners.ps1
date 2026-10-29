# Media of the Nexus description page (About), the house style of tools/nexusgallery.ps1 (Cinzel capitals gold to
# lilac with a violet glow, gold seams and rules, dark violet grading, the DaeronAira sigil):
#   * section banners 1200x150: b_*.jpg – a darkened game frame (or plain violet), the English title large between rules;
#   * section pictures 1200 wide: p_*.jpg – game frames in panels with gold seams and English captions.
# Frames: shots/test_nxd_*.png (tests nx_* in Tests.lua, English game: NX_PRE= NX_TESTS="nx_kinds ..." sh tools/nexusshots3.sh),
# copied to shots/nxd_*.png once chosen. Output: downloads/nexus/description/.
#   powershell -File tools\nexusbanners.ps1 [-Only b_army,p_kinds]
param([string[]]$Only)
Add-Type -AssemblyName System.Drawing
$Root = Split-Path $PSScriptRoot
$Out = Join-Path $Root 'downloads\nexus\description'; New-Item -ItemType Directory -Force $Out | Out-Null
$pfc = New-Object Drawing.Text.PrivateFontCollection
$pfc.AddFontFile((Join-Path $PSScriptRoot 'fonts\Cinzel.ttf'))
$Cinzel = $pfc.Families[0]
$Gold = [Drawing.Color]::FromArgb(255, 238, 205, 140); $Lilac = [Drawing.Color]::FromArgb(255, 226, 206, 255)
$Violet = [Drawing.Color]::FromArgb(255, 160, 95, 255)
$Ink = [Drawing.Color]::FromArgb(255, 10, 6, 16)
$script:W = 1200; $script:H = 150

function P($rel) { Join-Path $Root $rel }
function Want($name) { -not $Only -or (@($Only | ForEach-Object { $_ -split "," }) -contains $name) }  # -Only a,b (one string from -File)
function New-Canvas($w, $h) { $script:W = $w; $script:H = $h
  $b = New-Object Drawing.Bitmap $w, $h; $g = [Drawing.Graphics]::FromImage($b)
  $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
  $g.Clear($Ink); return @($b, $g) }
# (part of) an image cover-fitted into the rectangle; crop = x, y, w, h of the source
function Draw-Cover($g, $file, $rx, $ry, $rw, $rh, $crop = $null) {
  $img = [Drawing.Image]::FromFile((P $file))
  if ($crop) { $sx, $sy, $sw, $sh = $crop } else { $sx = 0; $sy = 0; $sw = $img.Width; $sh = $img.Height }
  $k = [Math]::Max($rw / $sw, $rh / $sh); $cw = $rw / $k; $ch = $rh / $k
  $src = New-Object Drawing.RectangleF ($sx + ($sw - $cw) / 2), ($sy + ($sh - $ch) / 2), $cw, $ch
  $g.DrawImage($img, (New-Object Drawing.RectangleF $rx, $ry, $rw, $rh), $src, 'Pixel'); $img.Dispose()
}
function Fill($g, $a, $r, $gg, $bb, $x = 0, $y = 0, $w = $script:W, $h = $script:H) {
  $g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($a, $r, $gg, $bb))), $x, $y, $w, $h) }
function Vignette($g, $strength = 200) {
  $p = New-Object Drawing.Drawing2D.GraphicsPath; $p.AddEllipse(-$script:W * 0.25, -$script:H * 0.3, $script:W * 1.5, $script:H * 1.6)
  $b = New-Object Drawing.Drawing2D.PathGradientBrush $p
  $b.CenterColor = [Drawing.Color]::FromArgb(0, 0, 0, 0); $b.SurroundColors = @([Drawing.Color]::FromArgb($strength, 6, 2, 12))
  $b.FocusScales = New-Object Drawing.PointF 0.55, 0.5
  $g.FillRectangle($b, 0, 0, $script:W, $script:H)
}
function Shade($g, $y0, $y1, $a0, $a1) {
  $r = New-Object Drawing.Rectangle 0, ($y0 - 1), $script:W, ($y1 - $y0 + 2)
  $b = New-Object Drawing.Drawing2D.LinearGradientBrush $r, ([Drawing.Color]::FromArgb($a0, 8, 4, 14)), ([Drawing.Color]::FromArgb($a1, 8, 4, 14)), 90
  $b.WrapMode = 'TileFlipXY'; $g.FillRectangle($b, 0, $y0, $script:W, $y1 - $y0)
}
# The house title (centre at cx, cy); returns its width.
function Title($g, $text, $size, $cy, $cx = $script:W / 2) {
  $fmt = New-Object Drawing.StringFormat; $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
  $path = New-Object Drawing.Drawing2D.GraphicsPath
  $path.AddString($text, $Cinzel, [int][Drawing.FontStyle]::Regular, $size, (New-Object Drawing.RectangleF ($cx - 1900), ($cy - $size), 3800, ($size * 2)), $fmt)
  foreach ($wd in 34, 22, 12) { $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(38, $Violet.R, $Violet.G, $Violet.B)), ($wd * $size / 100); $pen.LineJoin = 'Round'; $g.DrawPath($pen, $path) }
  $pen = New-Object Drawing.Pen $Ink, ([Math]::Max(3, 7 * $size / 100)); $pen.LineJoin = 'Round'; $g.DrawPath($pen, $path)
  $bb = $path.GetBounds()
  $fill = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.RectangleF $bb.X, ($bb.Y - 1), $bb.Width, ($bb.Height + 2))), $Gold, $Lilac, 90
  $g.FillPath($fill, $path)
  $g.DrawPath((New-Object Drawing.Pen $fill, ([Math]::Max(1, 1.6 * $size / 100))), $path)
  return $bb.Width
}
function Text($g, $text, $size, $x, $y, $w, $color, $align = 'Center') {
  $f = New-Object Drawing.Font $Cinzel, $size, ([Drawing.FontStyle]::Regular), 'Pixel'
  $fmt = New-Object Drawing.StringFormat; $fmt.Alignment = $align
  $g.TextRenderingHint = 'AntiAliasGridFit'
  $sh = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(220, 0, 0, 0))
  foreach ($d in @(@(2, 2), @(-1, 1), @(1, -1))) { $g.DrawString($text, $f, $sh, (New-Object Drawing.RectangleF ($x + $d[0]), ($y + $d[1]), $w, ($size * 3)), $fmt) }
  $g.DrawString($text, $f, (New-Object Drawing.SolidBrush $color), (New-Object Drawing.RectangleF $x, $y, $w, ($size * 3)), $fmt)
}
function Diamond($g, $cx, $cy, $r) {
  $d = New-Object Drawing.Drawing2D.GraphicsPath
  $d.AddPolygon([Drawing.PointF[]]@((New-Object Drawing.PointF $cx, ($cy - $r)), (New-Object Drawing.PointF ($cx + $r), $cy), (New-Object Drawing.PointF $cx, ($cy + $r)), (New-Object Drawing.PointF ($cx - $r), $cy)))
  $g.FillPath((New-Object Drawing.SolidBrush $Gold), $d)
}
# A gold rule from x0 to x1 at y, fading toward the far end (fade = 'left' | 'right' | 'none'), a diamond at the near end.
function Rule($g, $x0, $x1, $y, $fade = 'none') {
  $a = [Drawing.Color]::FromArgb(230, $Gold.R, $Gold.G, $Gold.B); $z = [Drawing.Color]::FromArgb(0, $Gold.R, $Gold.G, $Gold.B)
  $rect = New-Object Drawing.RectangleF ([Math]::Min($x0, $x1) - 1), $y, ([Math]::Abs($x1 - $x0) + 2), 2
  if ($fade -eq 'left') { $br = New-Object Drawing.Drawing2D.LinearGradientBrush $rect, $z, $a, 0 }
  elseif ($fade -eq 'right') { $br = New-Object Drawing.Drawing2D.LinearGradientBrush $rect, $a, $z, 0 }
  else { $br = New-Object Drawing.SolidBrush $a }
  $g.FillRectangle($br, [Math]::Min($x0, $x1), $y, [Math]::Abs($x1 - $x0), 2)
}
function Icon($g, $key, $x, $y, $size) {
  $img = [Drawing.Image]::FromFile((P "src\Icons\$key.png"))
  $g.DrawImage($img, [int]$x, [int]$y, [int]$size, [int]$size); $img.Dispose()
  $g.DrawRectangle((New-Object Drawing.Pen ([Drawing.Color]::FromArgb(150, $Gold.R, $Gold.G, $Gold.B)), 1), [int]$x, [int]$y, [int]$size, [int]$size)
}
function Sigil($g, $size = 30) {
  Icon $g 'monarch' ($script:W - $size - 14) 12 $size
  Text $g 'DAERONAIRA' ([int]($size * 0.36)) ($script:W - 200) (14 + $size + 2) (186 + $size * 0) ([Drawing.Color]::FromArgb(200, $Lilac.R, $Lilac.G, $Lilac.B)) 'Far'
}
function Save($b, $g, $name) {
  $enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
  $p = New-Object Drawing.Imaging.EncoderParameters 1; $p.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]92)
  $b.Save((Join-Path $Out "$name.jpg"), $enc, $p); $g.Dispose(); $b.Dispose(); "saved $name"
}

# ---------- banners ----------
# bg: a frame and its crop, or $null for plain violet
function Banner($name, $title, $bg, $crop) {
  if (-not (Want $name)) { return }
  $b, $g = New-Canvas 1200 150
  if ($bg) {
    Draw-Cover $g $bg 0 0 1200 150 $crop
    Fill $g 150 14 6 26
    Fill $g 70 40 12 70
  } else {
    $lg = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.Rectangle 0, 0, 1200, 150)), ([Drawing.Color]::FromArgb(255, 30, 12, 52)), ([Drawing.Color]::FromArgb(255, 10, 6, 16)), 90
    $g.FillRectangle($lg, 0, 0, 1200, 150)
  }
  Vignette $g 210
  # thin gold frame lines top and bottom, fading to the sides
  Rule $g 0 600 9 'left'; Rule $g 600 1200 9 'right'
  Rule $g 0 600 139 'left'; Rule $g 600 1200 139 'right'
  $tw = Title $g $title.ToUpper() 58 78
  $gap = 34; $l = 600 - $tw / 2 - $gap; $r = 600 + $tw / 2 + $gap
  Rule $g ([Math]::Max(60, $l - 260)) $l 78 'left'; Diamond $g $l 79 7
  Rule $g $r ([Math]::Min(1140, $r + 260)) 78 'right'; Diamond $g $r 79 7
  Sigil $g 26
  Save $b $g $name
}

# A thin banner 1200x90 for the small sections (Getting Started, FAQ, Requirements...): the same look, smaller title.
function SmallBanner($name, $title, $bg, $crop) {
  if (-not (Want $name)) { return }
  $b, $g = New-Canvas 1200 90
  if ($bg) {
    Draw-Cover $g $bg 0 0 1200 90 $crop
    Fill $g 175 14 6 26
    Fill $g 60 40 12 70
  } else {
    $lg = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.Rectangle 0, 0, 1200, 90)), ([Drawing.Color]::FromArgb(255, 30, 12, 52)), ([Drawing.Color]::FromArgb(255, 10, 6, 16)), 90
    $g.FillRectangle($lg, 0, 0, 1200, 90)
  }
  Vignette $g 200
  Rule $g 0 600 5 'left'; Rule $g 600 1200 5 'right'
  Rule $g 0 600 83 'left'; Rule $g 600 1200 83 'right'
  $tw = Title $g $title.ToUpper() 36 47
  $gap = 26; $l = 600 - $tw / 2 - $gap; $r = 600 + $tw / 2 + $gap
  Rule $g ([Math]::Max(80, $l - 220)) $l 46 'left'; Diamond $g $l 47 5
  Rule $g $r ([Math]::Min(1120, $r + 220)) 46 'right'; Diamond $g $r 47 5
  Icon $g 'monarch' (1200 - 20 - 26) 32 26
  Save $b $g $name
}

# The showcase at the very top of the description, 1200x500: the army frame of the cover, the name large, the motto.
function TopCover($name, $bg, $crop) {
  if (-not (Want $name)) { return }
  $b, $g = New-Canvas 1200 500
  Draw-Cover $g $bg 0 0 1200 500 $crop
  Fill $g 55 30 10 60
  Vignette $g 190
  Shade $g 0 70 170 0
  Shade $g 250 500 0 245
  Rule $g 0 600 10 'left'; Rule $g 600 1200 10 'right'
  Rule $g 0 600 489 'left'; Rule $g 600 1200 489 'right'
  $tw = Title $g 'SHADOW SOVEREIGN' 78 362
  $gap = 30; $l = 600 - $tw / 2 - $gap; $r = 600 + $tw / 2 + $gap
  Rule $g ([Math]::Max(20, $l - 180)) $l 362 'left'; Diamond $g $l 363 8
  Rule $g $r ([Math]::Min(1180, $r + 180)) 362 'right'; Diamond $g $r 363 8
  Text $g 'Bind the fallen.  Command the host.' 30 0 418 1200 $Lilac
  Text $g 'A summoner class for Divinity: Original Sin 2' 17 0 458 1200 ([Drawing.Color]::FromArgb(210, $Gold.R, $Gold.G, $Gold.B))
  Sigil $g 40
  Save $b $g $name
}

# ---------- section pictures ----------
# Panels in one row across (x0..x1, y0..y1): items = @(file, crop); slanted gold seams like the gallery.
# widths: optional share of each panel (e.g. @(7, 5)); equal by default
function Panels($g, $items, $y0, $y1, $slant = 40, $grade = 60, $widths = $null) {
  $n = $items.Count; $hh = $y1 - $y0
  if (-not $widths) { $widths = @(1) * $n }
  $sum = 0; foreach ($w in $widths) { $sum += $w }
  $edges = @(0); $acc = 0; foreach ($w in $widths) { $acc += $w; $edges += $script:W * $acc / $sum }
  for ($i = 0; $i -lt $n; $i++) {
    $x0 = $edges[$i]; $x1 = $edges[$i + 1]
    $l0 = if ($i -eq 0) { -10 } else { $x0 + $slant / 2 }; $l1 = if ($i -eq 0) { -10 } else { $x0 - $slant / 2 }
    $r0 = if ($i -eq $n - 1) { $script:W + 10 } else { $x1 + $slant / 2 }; $r1 = if ($i -eq $n - 1) { $script:W + 10 } else { $x1 - $slant / 2 }
    $path = New-Object Drawing.Drawing2D.GraphicsPath
    $path.AddPolygon([Drawing.PointF[]]@((New-Object Drawing.PointF $l0, $y0), (New-Object Drawing.PointF $r0, $y0), (New-Object Drawing.PointF $r1, $y1), (New-Object Drawing.PointF $l1, $y1)))
    $state = $g.Save(); $g.SetClip($path)
    $bx = [Math]::Min($l0, $l1); $bw = [Math]::Max($r0, $r1) - $bx
    Draw-Cover $g $items[$i][0] $bx $y0 $bw $hh $items[$i][1]
    $g.FillPath((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($grade, 40, 12, 70))), $path)
    $g.Restore($state)
    if ($i -gt 0) {
      foreach ($wd in 7, 2) { $pen = New-Object Drawing.Pen ($(if ($wd -gt 5) { [Drawing.Color]::FromArgb(200, 8, 4, 14) } else { $Gold })), $wd
        $g.DrawLine($pen, ($x0 + $slant / 2), $y0, ($x0 - $slant / 2), $y1) }
    }
  }
}
function HSeam($g, $y) {
  $g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(200, 8, 4, 14))), 0, $y - 3, $script:W, 7)
  Rule $g 0 600 $y 'left'; Rule $g 600 $script:W $y 'right'
}
# Bounding box of a shadow (near-black pixels) inside x0..x1, y0..y1 of a frame: @(x, y, w, h). The shadows are black
# and violet on sand; rows/columns with few dark pixels (bush shade, stones) do not count.
function DarkBox($file, $x0, $y0, $x1, $y1, $step = 3, $min = 4) {
  $bmp = New-Object Drawing.Bitmap (P $file)
  $rect = New-Object Drawing.Rectangle 0, 0, $bmp.Width, $bmp.Height
  $data = $bmp.LockBits($rect, 'ReadOnly', [Drawing.Imaging.PixelFormat]::Format24bppRgb)
  $stride = $data.Stride; $buf = New-Object byte[] ($stride * $bmp.Height)
  [Runtime.InteropServices.Marshal]::Copy($data.Scan0, $buf, 0, $buf.Length); $bmp.UnlockBits($data); $bmp.Dispose()
  # sampled grid of dark cells; the shadow is the strongest column band, then the rows inside that band
  $nx = [int]((($x1 - $x0) / $step)); $ny = [int]((($y1 - $y0) / $step))
  $dark = New-Object bool[] ($nx * $ny); $cols = New-Object int[] $nx
  for ($j = 0; $j -lt $ny; $j++) { $y = $y0 + $j * $step; for ($k = 0; $k -lt $nx; $k++) {
    $i = $y * $stride + ($x0 + $k * $step) * 3
    if ($buf[$i + 2] -lt 14 -and $buf[$i + 1] -lt 10 -and $buf[$i] -lt 24) { $dark[$j * $nx + $k] = $true; $cols[$k]++ } } }
  function Band($cnt, $gapMax) { $peak = 0; for ($q = 1; $q -lt $cnt.Count; $q++) { if ($cnt[$q] -gt $cnt[$peak]) { $peak = $q } }
    $lim = [Math]::Max($min, $cnt[$peak] * 0.06); $a = $peak; $gap = 0
    for ($q = $peak - 1; $q -ge 0; $q--) { if ($cnt[$q] -ge $lim) { $a = $q; $gap = 0 } elseif (++$gap -gt $gapMax) { break } }
    $b = $peak; $gap = 0
    for ($q = $peak + 1; $q -lt $cnt.Count; $q++) { if ($cnt[$q] -ge $lim) { $b = $q; $gap = 0 } elseif (++$gap -gt $gapMax) { break } }
    return @($a, $b, $cnt[$peak]) }
  $ca, $cb, $cp = Band $cols 6
  if ($cp -lt $min) { return @($x0, $y0, ($x1 - $x0), ($y1 - $y0)) }
  $rowsN = New-Object int[] $ny
  for ($j = 0; $j -lt $ny; $j++) { for ($k = $ca; $k -le $cb; $k++) { if ($dark[$j * $nx + $k]) { $rowsN[$j]++ } } }
  $ra, $rb, $rp = Band $rowsN 8
  return @(($x0 + $ca * $step), ($y0 + $ra * $step), (($cb - $ca + 1) * $step), (($rb - $ra + 1) * $step))
}
# A crop of aspect w:h around a box with a margin, kept inside the frame's safe area (x0..x1, y0..y1).
function FitCrop($box, $aspect, $margin = 1.25, $x0 = 0, $y0 = 0, $x1 = 1340, $y1 = 795) {
  $bx, $by, $bw, $bh = $box
  $cx = $bx + $bw / 2; $cy = $by + $bh / 2
  $h = [Math]::Max($bh * $margin, $bw * $margin / $aspect); $w = $h * $aspect
  if ($h -gt $y1 - $y0) { $h = $y1 - $y0; $w = $h * $aspect }
  $x = [Math]::Min([Math]::Max($cx - $w / 2, $x0), $x1 - $w); $y = [Math]::Min([Math]::Max($cy - $h / 2, $y0), $y1 - $h)
  return @([int]$x, [int]$y, [int]$w, [int]$h)
}
# a caption plate low in a cell: dark band, gold name
function Caption($g, $text, $cx, $y, $w, $size = 20, $color = $Gold) {
  Text $g $text $size ($cx - $w / 2) $y $w $color
}
function Picture($name, $h, [scriptblock]$draw) {
  if (-not (Want $name)) { return }
  $b, $g = New-Canvas 1200 $h
  & $draw $g
  Sigil $g 30
  Save $b $g $name
}

# UI frames (menus, windows): the whole crop fits in the rectangle, the rest stays dark.
function Draw-Contain($g, $file, $rx, $ry, $rw, $rh, $crop) {
  $img = [Drawing.Image]::FromFile((P $file))
  $sx, $sy, $sw, $sh = $crop
  $k = [Math]::Min($rw / $sw, $rh / $sh); $dw = $sw * $k; $dh = $sh * $k
  $g.DrawImage($img, (New-Object Drawing.RectangleF ($rx + ($rw - $dw) / 2), ($ry + ($rh - $dh) / 2), $dw, $dh), (New-Object Drawing.RectangleF $sx, $sy, $sw, $sh), 'Pixel'); $img.Dispose()
}

# ================= layout =================
# crops of the 1600x900 frames: x < 1340 (the minimap), y between the portraits/turn bar and the hotbar
Banner 'b_features' 'Features' 'shots\nxd_bat_5.png' @(160, 260, 1180, 148)
Banner 'b_story' 'A Story of Its Own' 'shots\nx3_kael_a.png' @(150, 120, 1180, 148)
Banner 'b_army' 'The Shadow Army' 'shots\nxd_bat4_7.png' @(160, 360, 1180, 148)
Banner 'b_kinds' 'Kinds of Shadows' 'shots\nxd_lineup.png' @(0, 430, 1330, 166)
Banner 'b_skills' 'Skills' 'shots\nxd_collapse.png' @(160, 300, 1180, 148)
Banner 'b_merchants' 'Shadow Merchants' 'shots\nxd_merchant.png' @(160, 300, 1180, 148)
Banner 'b_sets' 'Armour Sets' 'shots\nxd_set_SOVEREIGN.png' @(160, 200, 1180, 148)
Banner 'b_install' 'Installation' $null $null
# the thin banners of the small sections (1200x90)
SmallBanner 'b_start' 'Getting Started' 'shots\nxd_lineup.png' @(0, 470, 1330, 100)
SmallBanner 'b_faq' 'FAQ' 'shots\nxd_bat_5.png' @(160, 300, 1180, 90)
SmallBanner 'b_requirements' 'Requirements' $null $null
SmallBanner 'b_uninstall' 'Uninstalling' $null $null
SmallBanner 'b_compat' 'Compatibility' 'shots\nxd_set_SOVEREIGN.png' @(160, 260, 1180, 90)
SmallBanner 'b_credits' 'Credits' 'shots\nx3_kael_a.png' @(150, 180, 1180, 90)
# the showcase on top: the cover's army frame without its own title (the cover's lettering starts at y 805)
TopCover 'top_cover' 'downloads\nexus\cover.jpg' @(0, 0, 1920, 800)

# 8 kinds: two rows of four, each shadow found in its frame (DarkBox), the name under it
Picture 'p_kinds' 600 { param($g)
  $kinds = @(@('WARRIOR', 'Warrior'), @('HUNTER', 'Hunter'), @('GUARDIAN', 'Guardian'), @('WARLOCK', 'Warlock'),
             @('NECRO', 'Necromancer'), @('SPAWN', 'Void Spawn'), @('BEAST', 'Beast'), @('KNIGHT', 'Knight'))
  for ($row = 0; $row -lt 2; $row++) {
    $items = @(); for ($c = 0; $c -lt 4; $c++) { $k = $kinds[$row * 4 + $c][0]; $f = "shots\nxd_kind_$k.png"
      $items += , @($f, (FitCrop (DarkBox $f 300 0 1340 795) 1.0 1.35)) }
    Panels $g $items ($row * 300) ($row * 300 + 300) 30 40
  }
  Shade $g 230 300 0 200; Shade $g 530 600 0 220
  HSeam $g 300
  for ($i = 0; $i -lt 8; $i++) { $cx = 150 + ($i % 4) * 300; $y = [Math]::Floor($i / 4) * 300 + 258
    Caption $g $kinds[$i][1].ToUpper() $cx $y 280 24 }
}

# 4 armour sets on the hero (frames: the hero in the middle of the 1600x900 frame), icon and name under each
Picture 'p_sets' 600 { param($g)
  $sets = @(@('DUSK', 'Duskwalker', 'set_dusk'), @('CRIMSON', 'Crimson Knight', 'set_crimson'), @('SWARM', 'Swarm King', 'set_swarm'), @('SOVEREIGN', 'Shadow Sovereign', 'set_sovereign'))
  Panels $g @(foreach ($s in $sets) { , @("shots\nxd_set_$($s[0]).png", @(585, 5, 430, 790)) }) 0 600 36 45
  Shade $g 400 600 0 235
  for ($i = 0; $i -lt 4; $i++) { $cx = 150 + $i * 300
    Icon $g $sets[$i][2] ($cx - 30) 470 60
    Caption $g $sets[$i][1].ToUpper() $cx 540 290 22 }
}

# The army in battle: three moments of one fight (frames at the shadows' casts), the line of tactics under them
Picture 'p_battle' 600 { param($g)
  Panels $g @(@('shots\nxd_bat4_7.png', @(160, 230, 760, 560)), @('shots\nxd_bat4_5.png', @(300, 112, 700, 600))) 0 600 50 35 @(3, 2)
  Shade $g 470 600 0 235
  Caption $g 'THE ARMY FIGHTS ON ITS OWN' 600 500 1100 34
  Caption $g 'Focus fire  ·  Armour first  ·  Guard the Sovereign  ·  Kite  ·  Hide' 600 548 1100 22 $Lilac
}

# «Muster the Army»: the Code's window over the scene (top), the menu with the Code in its greeting (bottom); the
# speaker line with the save's Russian hero name is cut off (the crop starts at the Code line)
Picture 'p_muster' 494 { param($g)
  Draw-Cover $g 'shots\nxd_muster_box.png' 0 0 1200 300 @(215, 312, 1170, 268)  # below the overhead line of the code
  Draw-Cover $g 'shots\nxd_muster_strict.png' 0 300 1200 146 @(300, 632, 1000, 122)  # the code and menu lines 1-2 (the shadows' lines carry the test corpses' odd epithets)
  HSeam $g 300
  Fill $g 255 10 6 16 0 446 1200 48
  Rule $g 0 600 446 'left'; Rule $g 600 1200 446 'right'
  Caption $g 'MUSTER THE ARMY  ·  THE CODE OF THE HOST' 600 456 1100 24
}

# A shadow merchant called out of the hero's shadow (left), his goods (right: only his side of the window – the
# hero's side carries the save's Russian name)
Picture 'p_merchant' 600 { param($g)
  Panels $g @(@('shots\nxd_merchant.png', @(560, 60, 760, 730)), @('shots\nxd_trade.png', @(860, 30, 520, 600))) 0 600 50 30 @(7, 5)
  Shade $g 480 600 0 235
  Caption $g 'SHADOW MERCHANTS' 600 500 1100 34
  Caption $g 'Class books and gear in every act  ·  or call one out of your own shadow' 600 548 1100 22 $Lilac
}

# The two shadows who remember: Oddo the Chronicler and Sir Kael Orven
Picture 'p_unique' 600 { param($g)
  Panels $g @(@('shots\nxd_uq_O_alone.png', @(640, 0, 320, 470)), @('shots\nxd_unique.png', @(300, 40, 1000, 750)), @('shots\nxd_uq_K_alone.png', @(680, 0, 300, 440))) 0 600 50 35 @(4, 5, 4)
  Shade $g 470 600 0 235
  Caption $g 'ODDO THE CHRONICLER' 200 520 380 24
  Caption $g 'SIR KAEL ORVEN' 1000 520 380 24
  Caption $g 'Unique shadows with their own skills, talks and quests' 600 560 1100 20 $Lilac
}

# p_battle again (2026-10-30): the dark graveyard stage, no outlines (testenv), no Guardian (no Shadow Armour popups)
Picture 'p_battle2' 600 { param($g)
  Panels $g @(@('shots\nxd_bat2_army.png', @(0, 150, 560, 550)), @('shots\nxd_bat2_hero.png', @(820, 290, 600, 530))) 0 600 50 35
  Shade $g 470 600 0 235
  Caption $g 'THE ARMY FIGHTS ON ITS OWN' 600 500 1100 34
  Caption $g 'Focus fire  ·  Armour first  ·  Guard the Sovereign  ·  Kite  ·  Hide' 600 548 1100 22 $Lilac
}
