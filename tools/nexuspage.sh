#!/bin/sh
# All Nexus page images from the shots of tools/nexusshots.sh (+ shots/en_skills.png) into downloads/nexus as JPG
# (quality 92; Nexus image size limits), plus the release zip.   sh tools/nexuspage.sh
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
O=downloads/nexus; mkdir -p $O
VER=$(grep -o "^const VERSION = '[0-9.]*'" tools/build.js | grep -o "[0-9.]*")
art() { powershell -NoProfile -ExecutionPolicy Bypass -File tools/nexusart.ps1 "$@" >/dev/null; }
art -Src shots/nx_army.png -Out $O/cover.png -Title "SHADOW SOVEREIGN" -Sub "A summoner class: bind the shadows of the fallen and lead them to war"
art -Src shots/nx_summon_2.png -Out $O/g1_summon.png -NoText
art -Src shots/nx_hero.png -Out $O/g2_set_aura.png -NoText
art -Src shots/en_skills.png -Out $O/g3_skillbook.png -NoText -Crop "0,0,1600,900"
art -Src shots/nx_fight_start.png -Out $O/g5_battle.png -NoText
node -e "
const en=require('./src/i18n/en.json');const {SKILLS}=require('./tools/iconprompts.js');
require('fs').writeFileSync('$O/skills.txt',Object.keys(SKILLS).map(k=>k+'\t'+en[k+'_DisplayName']).join('\n'))"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/nexusicons.ps1 -List $O/skills.txt -Out $O/g4_skills.png -Header "29 Skills" -Cols 6 >/dev/null
rm -f $O/skills.txt
powershell -NoProfile -Command "
Add-Type -AssemblyName System.Drawing
\$enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { \$_.MimeType -eq 'image/jpeg' }
\$p = New-Object Drawing.Imaging.EncoderParameters 1
\$p.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]92)
foreach (\$f in Get-ChildItem '$O\*.png') { \$i = [Drawing.Image]::FromFile(\$f.FullName); \$jpg = [IO.Path]::ChangeExtension(\$f.FullName, '.jpg'); \$i.Save(\$jpg, \$enc, \$p); \$i.Dispose(); Remove-Item \$f.FullName }
"
rm -f $O/ShadowSovereign-*.zip
(cd build && powershell -NoProfile -Command "Compress-Archive -Path 'ShadowSovereign.pak' -DestinationPath '../$O/ShadowSovereign-$VER.zip'")
ls -la $O
