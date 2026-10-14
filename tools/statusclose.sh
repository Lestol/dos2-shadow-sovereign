#!/bin/sh
# Close-up of status visuals on the hero: each status applied for 8 s, full-resolution shot cropped around the hero.
#   sh tools/statusclose.sh <out-name> <STATUS> [<STATUS> ...]   -> shots/<out-name>.png
# Windowed test env, game closed after.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
OUT=$1; shift
KEEP=1 sh tools/gamelua.sh "return 'ready'" >/dev/null
LIST=""
for s in "$@"; do
  sh tools/cmd.sh "lua local h=Osi.CharacterGetHostCharacter() Osi.ApplyStatus(h,'$s',8.0,1,h) return 'st'" 2 >/dev/null
  sleep 2
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/sc.png -Scale 0.5 >/dev/null
  powershell -NoProfile -Command "Add-Type -AssemblyName System.Drawing; \$im=[Drawing.Image]::FromFile('$(cygpath -w shots/sc.png)'); \$b=New-Object Drawing.Bitmap 360,420; \$g=[Drawing.Graphics]::FromImage(\$b); \$g.DrawImage(\$im,(New-Object Drawing.Rectangle 0,0,360,420),(New-Object Drawing.Rectangle 620,230,360,420),'Pixel'); \$b.Save('$(cygpath -w shots/sc_$s.png)'); \$im.Dispose()"
  LIST="$LIST shots/sc_$s.png"
  sh tools/cmd.sh "lua Osi.RemoveStatus(Osi.CharacterGetHostCharacter(),'$s') return 'rm'" 2 >/dev/null
  sleep 1
done
powershell -NoProfile -ExecutionPolicy Bypass -File tools/montage.ps1 -Out "shots/$OUT.png" -Cols 4 -Width 300 $LIST | tail -1
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
