# Nexus gallery in the author's house style (DaeronAira): 1920x1080 images, painted art (downloads/art) or game frames
# graded toward black/violet, Cinzel capitals filled gold-to-lilac with a dark outline and violet glow, slanted gold
# seams between panels, a vignette, and our crown icon as a sigil in the corner. Output: downloads/nexus/gallery/*.jpg
#   powershell -File tools\nexusgallery.ps1 [-NoText]   (-NoText: same pictures without titles, captions, rules and the
#   author sigil -> downloads/nexus/gallery_notext)
param([switch]$NoText)
Add-Type -AssemblyName System.Drawing
$Root = Split-Path $PSScriptRoot
$Out = Join-Path $Root $(if ($NoText) { 'downloads\nexus\gallery_notext' } else { 'downloads\nexus\gallery' }); New-Item -ItemType Directory -Force $Out | Out-Null
$W = 1920; $H = 1080
$pfc = New-Object Drawing.Text.PrivateFontCollection
$pfc.AddFontFile((Join-Path $PSScriptRoot 'fonts\Cinzel.ttf'))
$Cinzel = $pfc.Families[0]
$Gold = [Drawing.Color]::FromArgb(255, 238, 205, 140); $Lilac = [Drawing.Color]::FromArgb(255, 226, 206, 255)
$Violet = [Drawing.Color]::FromArgb(255, 160, 95, 255)
$Ink = [Drawing.Color]::FromArgb(255, 10, 6, 16)

function P($rel) { Join-Path $Root $rel }
function New-Canvas { $b = New-Object Drawing.Bitmap $W, $H; $g = [Drawing.Graphics]::FromImage($b)
  $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
  $g.Clear($Ink); return @($b, $g) }

# Draw (part of) an image to cover the rectangle (cover-fit, centred on fx,fy of the source crop).
function Draw-Cover($g, $file, $rx, $ry, $rw, $rh, $crop = $null) {
  $img = [Drawing.Image]::FromFile((P $file))
  if ($crop) { $sx, $sy, $sw, $sh = $crop } else { $sx = 0; $sy = 0; $sw = $img.Width; $sh = $img.Height }
  $k = [Math]::Max($rw / $sw, $rh / $sh); $cw = $rw / $k; $ch = $rh / $k
  $src = New-Object Drawing.RectangleF ($sx + ($sw - $cw) / 2), ($sy + ($sh - $ch) / 2), $cw, $ch
  $g.DrawImage($img, (New-Object Drawing.RectangleF $rx, $ry, $rw, $rh), $src, 'Pixel'); $img.Dispose()
}
# Violet grading of a region: darken + tint (multiply-ish overlay), keeps highlights readable.
function Grade($g, $path, $alpha = 90) {
  $g.FillPath((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($alpha, 40, 12, 70))), $path)
}
function Rect-Path($x, $y, $w, $h) { $p = New-Object Drawing.Drawing2D.GraphicsPath; $p.AddRectangle((New-Object Drawing.RectangleF $x, $y, $w, $h)); $p }
# N slanted panels across the canvas: each gets a frame (file + crop), graded, gold seams between them.
function Panels($g, $items, $slant = 90) {
  $n = $items.Count; $pw = $W / $n
  for ($i = 0; $i -lt $n; $i++) {
    $x0 = $i * $pw; $x1 = ($i + 1) * $pw
    $l0 = if ($i -eq 0) { -10 } else { $x0 + $slant / 2 }; $l1 = if ($i -eq 0) { -10 } else { $x0 - $slant / 2 }
    $r0 = if ($i -eq $n - 1) { $W + 10 } else { $x1 + $slant / 2 }; $r1 = if ($i -eq $n - 1) { $W + 10 } else { $x1 - $slant / 2 }
    $path = New-Object Drawing.Drawing2D.GraphicsPath
    $path.AddPolygon([Drawing.PointF[]]@((New-Object Drawing.PointF $l0, 0), (New-Object Drawing.PointF $r0, 0), (New-Object Drawing.PointF $r1, $H), (New-Object Drawing.PointF $l1, $H)))
    $state = $g.Save(); $g.SetClip($path)
    $bx = [Math]::Min($l0, $l1); $bw = [Math]::Max($r0, $r1) - $bx
    Draw-Cover $g $items[$i][0] $bx 0 $bw $H $items[$i][1]
    Grade $g $path 70
    $g.Restore($state)
    if ($i -gt 0) {
      foreach ($wd in 9, 3) { $pen = New-Object Drawing.Pen ($(if ($wd -gt 5) { [Drawing.Color]::FromArgb(200, 8, 4, 14) } else { $Gold })), $wd
        $g.DrawLine($pen, ($x0 + $slant / 2), 0, ($x0 - $slant / 2), $H) }
    }
  }
}
function Vignette($g, $strength = 200) {
  $p = New-Object Drawing.Drawing2D.GraphicsPath; $p.AddEllipse(-$W * 0.25, -$H * 0.3, $W * 1.5, $H * 1.6)
  $b = New-Object Drawing.Drawing2D.PathGradientBrush $p
  $b.CenterColor = [Drawing.Color]::FromArgb(0, 0, 0, 0); $b.SurroundColors = @([Drawing.Color]::FromArgb($strength, 6, 2, 12))
  $b.FocusScales = New-Object Drawing.PointF 0.55, 0.5
  $g.FillRectangle($b, 0, 0, $W, $H)
}
function Shade-Bottom($g, $from = 600, $alpha = 235) {
  $r = New-Object Drawing.Rectangle 0, ($from - 1), $W, ($H - $from + 2)
  $b = New-Object Drawing.Drawing2D.LinearGradientBrush $r, ([Drawing.Color]::FromArgb(0, 8, 4, 14)), ([Drawing.Color]::FromArgb($alpha, 8, 4, 14)), 90
  $b.WrapMode = 'TileFlipXY'; $g.FillRectangle($b, 0, $from, $W, $H - $from)
}
function Shade-Top($g, $to = 260, $alpha = 225) {
  $r = New-Object Drawing.Rectangle 0, -1, $W, ($to + 2)
  $b = New-Object Drawing.Drawing2D.LinearGradientBrush $r, ([Drawing.Color]::FromArgb($alpha, 8, 4, 14)), ([Drawing.Color]::FromArgb(0, 8, 4, 14)), 90
  $b.WrapMode = 'TileFlipXY'; $g.FillRectangle($b, 0, 0, $W, $to)
}
# The house title: Cinzel caps, gold->lilac vertical gradient, dark outline, violet glow. Centre-aligned at cx.
function Title($g, $text, $size, $cy, $cx = $W / 2, $bold = $true) {
  if ($NoText) { return }
  $fmt = New-Object Drawing.StringFormat; $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
  $path = New-Object Drawing.Drawing2D.GraphicsPath
  $path.AddString($text, $Cinzel, [int][Drawing.FontStyle]::Regular, $size, (New-Object Drawing.RectangleF ($cx - 1900), ($cy - $size), 3800, ($size * 2)), $fmt)
  foreach ($wd in 34, 22, 12) { $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(38, $Violet.R, $Violet.G, $Violet.B)), ($wd * $size / 100); $pen.LineJoin = 'Round'; $g.DrawPath($pen, $path) }
  $pen = New-Object Drawing.Pen $Ink, ([Math]::Max(3, 7 * $size / 100)); $pen.LineJoin = 'Round'; $g.DrawPath($pen, $path)
  $bb = $path.GetBounds()
  $fill = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.RectangleF $bb.X, ($bb.Y - 1), $bb.Width, ($bb.Height + 2))), $Gold, $Lilac, 90
  $g.FillPath($fill, $path)
  if ($bold) { $g.DrawPath((New-Object Drawing.Pen $fill, ([Math]::Max(1, 1.6 * $size / 100))), $path) }
}
function Text($g, $text, $size, $x, $y, $w, $color, $align = 'Center', $style = 'Regular', $family = $null) {
  if ($NoText) { return }
  if (-not $family) { $family = $Cinzel }
  $f = New-Object Drawing.Font $family, $size, ([Drawing.FontStyle]::$style), 'Pixel'
  $fmt = New-Object Drawing.StringFormat; $fmt.Alignment = $align
  $g.TextRenderingHint = 'AntiAliasGridFit'
  $sh = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(200, 0, 0, 0))
  $g.DrawString($text, $f, $sh, (New-Object Drawing.RectangleF ($x + 2), ($y + 2), $w, ($size * 3)), $fmt)
  $g.DrawString($text, $f, (New-Object Drawing.SolidBrush $color), (New-Object Drawing.RectangleF $x, $y, $w, ($size * 3)), $fmt)
}
function Rule($g, $cx, $y, $w) {
  if ($NoText) { return }
  $g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(220, $Gold.R, $Gold.G, $Gold.B))), [int]($cx - $w / 2), [int]$y, [int]$w, 2)
  $d = New-Object Drawing.Drawing2D.GraphicsPath
  $d.AddPolygon([Drawing.PointF[]]@((New-Object Drawing.PointF $cx, ($y - 7)), (New-Object Drawing.PointF ($cx + 7), ($y + 1)), (New-Object Drawing.PointF $cx, ($y + 9)), (New-Object Drawing.PointF ($cx - 7), ($y + 1))))
  $g.FillPath((New-Object Drawing.SolidBrush $Gold), $d)
}
function Icon($g, $key, $x, $y, $size) {
  $img = [Drawing.Image]::FromFile((P "src\Icons\$key.png"))
  $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($img, [int]$x, [int]$y, [int]$size, [int]$size); $img.Dispose()
  $g.DrawRectangle((New-Object Drawing.Pen ([Drawing.Color]::FromArgb(150, $Gold.R, $Gold.G, $Gold.B)), 1), [int]$x, [int]$y, [int]$size, [int]$size)
}
function Sigil($g) {
  if ($NoText) { return }
  Icon $g 'monarch' ($W - 96) 28 64
  Text $g 'DAERONAIRA' 18 ($W - 260) 98 236 ([Drawing.Color]::FromArgb(210, $Lilac.R, $Lilac.G, $Lilac.B)) 'Far'
}
function Save($b, $g, $name) {
  $enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
  $p = New-Object Drawing.Imaging.EncoderParameters 1; $p.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]93)
  $b.Save((Join-Path $Out "$name.jpg"), $enc, $p); $g.Dispose(); $b.Dispose(); "saved $name"
}
$Sovereign = 'Target_SM_Arise','Shout_SM_ShadowArmy','Shout_SM_Recall','Shout_SM_Dismiss','Target_SM_ShadowExchange','Shout_SM_Command','Target_SM_Sacrifice','Shout_SM_DarkRestoration','Shout_SM_MonarchDomain','Shout_SM_Awakening','Shout_SM_Order','Shout_SM_ArmyMenu'
$Crusher = 'Target_SM_CrushingGrip','Target_SM_RulersAuthority','Target_SM_Repulse','Rush_SM_ShadowRush','Target_SM_ShadowClaws','Target_SM_ArmorBreak','Shout_SM_ShadowBurst','Shout_SM_KillingIntent','Target_SM_Execute','Target_SM_ShadowCollapse'
$DarkLord = 'Target_SM_MarkOfMonarch','Shout_SM_Stealth','Shout_SM_ShadowArmor','Shout_SM_Devotion','Shout_SM_DarkVeil','Shout_SM_Eclipse','Shout_SM_CallMerchant'

# 1. Cover.
$b, $g = New-Canvas
Draw-Cover $g 'downloads\art\gpt_cover2.png' 0 0 $W $H
Vignette $g 150; Shade-Bottom $g 560 240
Text $g "DAERONAIRA'S" 40 0 690 $W $Lilac
Title $g 'SHADOW SOVEREIGN' 150 820
Rule $g ($W / 2) 915 760
Text $g 'SUMMONER  CLASS' 46 0 938 $W ([Drawing.Color]::FromArgb(255, 200, 160, 255))
Sigil $g; Save $b $g '01_cover'

# 2. Skills, by branch.
$b, $g = New-Canvas
Draw-Cover $g 'downloads\art\gpt_skillsbg2.png' 0 0 $W $H
$g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(175, 8, 4, 14))), 0, 0, $W, $H)
Vignette $g 160
Title $g '29 SKILLS · 3 PATHS' 92 110
Rule $g ($W / 2) 175 640
$cols = @(@('THE SOVEREIGN', $Sovereign, 3), @('THE CRUSHER', $Crusher, 3), @('THE DARK LORD', $DarkLord, 3))
for ($c = 0; $c -lt 3; $c++) {
  $cx = 330 + $c * 630; $name, $keys, $per = $cols[$c]
  Text $g $name 40 ($cx - 300) 220 600 $Gold
  $s = 128; $gap = 26; $rowW = $per * $s + ($per - 1) * $gap
  for ($i = 0; $i -lt $keys.Count; $i++) {
    $x = $cx - $rowW / 2 + ($i % $per) * ($s + $gap); $y = 300 + [Math]::Floor($i / $per) * ($s + $gap)
    Icon $g $keys[$i] $x $y $s
  }
}
Text $g 'Three ultimates on 3 memory slots: Army Awakening · Shadow Collapse · Eclipse' 30 0 1000 $W $Lilac 'Center' 'Regular'
Sigil $g; Save $b $g '02_skills'

# 3. Class card.
$b, $g = New-Canvas
Draw-Cover $g 'downloads\art\cover_c_fix2.jpg' 560 0 1360 $H
$lg = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.Rectangle 0, 0, 1100, $H)), ([Drawing.Color]::FromArgb(255, 10, 6, 16)), ([Drawing.Color]::FromArgb(0, 10, 6, 16)), 0
$lg.WrapMode = 'TileFlipXY'; $g.FillRectangle((New-Object Drawing.SolidBrush $Ink), 0, 0, 560, $H); $g.FillRectangle($lg, 559, 0, 560, $H)
Title $g 'SHADOW SOVEREIGN' 76 120 470
Rule $g 470 175 560
$rat = @(@('Summoning', 5), @('Damage', 3), @('Control', 3), @('Survival', 4), @('Difficulty', 2))
for ($i = 0; $i -lt $rat.Count; $i++) {
  $y = 225 + $i * 66
  Text $g $rat[$i][0].ToUpper() 32 110 $y 380 $Lilac 'Near'
  for ($s = 0; $s -lt 5; $s++) {
    $col = if ($s -lt $rat[$i][1]) { $Gold } else { [Drawing.Color]::FromArgb(110, 120, 100, 150) }
    $cx = 520 + $s * 52; $cy = $y + 21
    $pts = for ($k = 0; $k -lt 10; $k++) { $r = if ($k % 2) { 9 } else { 21 }; $a = -[Math]::PI / 2 + $k * [Math]::PI / 5; New-Object Drawing.PointF ($cx + $r * [Math]::Cos($a)), ($cy + $r * [Math]::Sin($a)) }
    $g.FillPolygon((New-Object Drawing.SolidBrush $col), [Drawing.PointF[]]$pts)
  }
}
Text $g 'CORE SKILLS' 34 110 580 720 $Gold 'Near'
$core = 'Target_SM_Arise','Shout_SM_ShadowArmy','Shout_SM_Dismiss','Shout_SM_Order','Target_SM_CrushingGrip'
for ($i = 0; $i -lt 5; $i++) { Icon $g $core[$i] (110 + $i * 128) 640 108 }
Text $g 'Memory +2 · Constitution +1' 30 110 790 760 $Lilac 'Near'
Text $g 'Summoning +2 · Loremaster +1' 30 110 838 760 $Lilac 'Near'
Text $g 'Talent: Comeback Kid' 30 110 886 760 $Lilac 'Near'
Sigil $g; Save $b $g '03_class'

# 4. Bind the shadows of the fallen.
$b, $g = New-Canvas
Panels $g @(@('shots\nx_summon_2.png', @(530, 60, 500, 740)), @('shots\nx_army.png', @(380, 50, 500, 740)), @('shots\nx2_battle_2_2.png', @(630, 60, 500, 740)))
Shade-Top $g; Vignette $g 170; Shade-Bottom $g 640 245
Title $g 'BIND THE SHADOWS' 110 860
Text $g 'OF THE FALLEN – THEY FIGHT ON THEIR OWN' 40 0 945 $W $Lilac
Sigil $g; Save $b $g '04_army'

# 5. Eight kinds of shadows.
$b, $g = New-Canvas
Draw-Cover $g 'downloads\art\gpt_lineup.png' 0 165 $W 470
$sb = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.Rectangle 0, 545, $W, 92)), ([Drawing.Color]::FromArgb(0, 10, 6, 16)), $Ink, 90
$sb.WrapMode = 'TileFlipXY'; $g.FillRectangle($sb, 0, 546, $W, 90)
$tb = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.Rectangle 0, 164, $W, 62)), $Ink, ([Drawing.Color]::FromArgb(0, 10, 6, 16)), 90
$tb.WrapMode = 'TileFlipXY'; $g.FillRectangle($tb, 0, 165, $W, 60)
Title $g '8 KINDS OF SHADOWS' 96 90
$kinds = @(@('warrior', 'Warrior'), @('hunter', 'Hunter'), @('guardian', 'Guardian'), @('warlock', 'Warlock'), @('necro', 'Necromancer'), @('spawn', 'Void Spawn'), @('beast', 'Beast'), @('knight', 'Knight'))
for ($i = 0; $i -lt 8; $i++) {
  $x = 70 + $i * 226
  Icon $g $kinds[$i][0] ($x + 33) 720 130
  Text $g $kinds[$i][1].ToUpper() 26 ($x - 20) 865 236 $Lilac
}
Text $g 'The shadow depends on who the enemy was · Elite shadows rise from bosses' 30 0 960 $W $Gold
Sigil $g; Save $b $g '05_shadows'

# 6. Shadow merchants.
$b, $g = New-Canvas
Panels $g @(@('downloads\art\gpt_merchant_tall.png', @(0, 150, 1086, 1180)), @('shots\nx2_trade.png', @(945, 20, 420, 435)))
Shade-Top $g; Vignette $g 170; Shade-Bottom $g 650 245
Title $g 'SHADOW MERCHANTS' 108 860
Text $g 'CLASS BOOKS AND GEAR IN EVERY ACT · OR CALL ONE FROM YOUR SHADOW' 34 0 945 $W $Lilac
Sigil $g; Save $b $g '06_merchants'

# 7. Four armour sets.
$b, $g = New-Canvas
$sets = @(@('DUSK', 'DUSKWALKER', 'set_dusk'), @('CRIMSON', 'CRIMSON KNIGHT', 'set_crimson'), @('SWARM', 'SWARM KING', 'set_swarm'), @('SOVEREIGN', 'SHADOW SOVEREIGN', 'set_sovereign'))
Panels $g @(foreach ($s in $sets) { , @("shots\nx2_set_$($s[0]).png", @(610, 100, 340, 680)) }) 60
Shade-Top $g; Vignette $g 150; Shade-Bottom $g 560 245
Title $g '4 ARMOUR SETS' 104 120
for ($i = 0; $i -lt 4; $i++) {
  $cx = 240 + $i * 480
  Icon $g $sets[$i][2] ($cx - 48) 800 96
  Text $g $sets[$i][1] 28 ($cx - 230) 910 460 $Gold
}
Text $g 'Bonuses for the Sovereign and every shadow' 30 0 980 $W $Lilac
Sigil $g; Save $b $g '07_sets'

# 8. Smart army.
$b, $g = New-Canvas
Panels $g @(@('shots\nx2_battle_1_4.png', @(470, 60, 500, 740)), @('shots\nx2_grip_2.png', @(550, 80, 500, 700)), @('shots\nx2_battle_2_5.png', @(470, 60, 500, 740)))
Shade-Top $g; Vignette $g 170; Shade-Bottom $g 650 245
Title $g 'A SMART SHADOW ARMY' 100 860
Text $g 'FOCUS FIRE · ARMOUR FIRST · GUARD THE SOVEREIGN · KITE · HIDE' 34 0 945 $W $Lilac
Sigil $g; Save $b $g '08_ai'

# 9. Shadows of the Void and 10. Sir Kael: three slanted panels like the pages above (tools/nexusshots3.sh, frames kept
# as shots/nx3_*.png). Crops stay below the name line and above the "...'s turn" banner of the 1600x900 frames.
$b, $g = New-Canvas
Panels $g @(@('shots/nx3_void_a.png', @(330, 112, 430, 590)), @('shots/nx3_void_b.png', @(540, 112, 430, 590)), @('shots/nx3_void_c.png', @(560, 112, 430, 590)))
Shade-Top $g; Vignette $g 170; Shade-Bottom $g 650 245
Title $g 'SHADOWS OF THE VOID' 100 860
Text $g 'VOIDWOKEN, BEASTS AND BOSSES RISE WITH THEIR OWN ABILITIES' 34 0 945 $W $Lilac
Sigil $g; Save $b $g '09_void'

$b, $g = New-Canvas
Panels $g @(@('shots/nx3_kael_a.png', @(700, 112, 560, 590)), @('shots/nx3_kael_b.png', @(380, 112, 560, 590)))
Shade-Top $g; Vignette $g 170; Shade-Bottom $g 600 245
Title $g 'SIR KAEL ORVEN' 104 800
$k = @('kael', 'Target_SMS_KaelStrike', 'Shout_SMS_KaelBanner', 'Shout_SMS_KaelOath')
for ($i = 0; $i -lt 4; $i++) { Icon $g $k[$i] (712 + $i * 130) 865 96 }
Text $g 'THE CRIMSON KNIGHT · THE ONLY SHADOW WHO REMEMBERS HIS NAME' 30 0 990 $W $Gold
Sigil $g; Save $b $g '10_kael'

# 11. Act 1 – The Watch's Lantern (1.5.5: tools/nexusshots3.sh with NX_TESTS="act1_lantern demo_korvin demo_oddo",
# frames kept as shots/nx4_act1_*.png): the fight with Korvin, the lantern's flare, Oddo in battle.
$b, $g = New-Canvas
Panels $g @(@('shots/nx4_act1_a.png', @(410, 112, 430, 590)), @('shots/nx4_act1_b.png', @(600, 112, 430, 590)), @('shots/nx4_act1_c.png', @(430, 112, 430, 590)))
Shade-Top $g; Vignette $g 170; Shade-Bottom $g 650 245
Title $g "THE WATCH'S LANTERN" 100 860
Text $g 'ACT 1 · BROTHER KORVIN OF THE DUSK WATCH · ODDO THE CHRONICLER' 32 0 945 $W $Lilac
Sigil $g; Save $b $g '11_act1'

# 12. Oddo the Chronicler, the page like Sir Kael's (frames: shots/test_demo_od_1.png – his turn in the Korvin fight,
# shots/test_act1_dlg_oddo.png – his dialog; the crop stops above the dialog box).
$b, $g = New-Canvas
Panels $g @(@('shots/test_demo_od_1.png', @(330, 112, 560, 590)), @('shots/test_act1_dlg_oddo.png', @(500, 150, 560, 420)))
Shade-Top $g; Vignette $g 170; Shade-Bottom $g 600 245
Title $g 'ODDO THE CHRONICLER' 100 800
$k = @('oddo', 'Target_SMS_OddoFootnote', 'Target_SMS_OddoRewrite', 'WPN_SM_OddoQuill')
for ($i = 0; $i -lt 4; $i++) { Icon $g $k[$i] (712 + $i * 130) 865 96 }
Text $g 'THE SCRIBE OF THE SILENT HOST · HE WRITES DOWN EVERY NAME' 30 0 990 $W $Gold
Sigil $g; Save $b $g '12_oddo'
