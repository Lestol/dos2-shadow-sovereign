#!/bin/sh
# Character creation with the «Повелитель Теней» preset: start a new game (windowed test env), page the preset list
# to our class (compares the preset name with shots/cc_ref_name.png), screenshot shots/cc.png. Game left open.
# Then e.g.: sh tools/cmd.sh "lua return ..." ; close with taskkill + tools/testenv.ps1 off.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
(cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 45
for xy in "1190 304" "1188 305" "1188 350"; do powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click $xy" >/dev/null; sleep 4; done
sleep 66
for i in $(seq 1 30); do
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/cc.png -Scale 0.5 >/dev/null
  D=$(powershell -NoProfile -Command "Add-Type -AssemblyName System.Drawing; \$a=[Drawing.Bitmap]::FromFile('$(cygpath -w shots/cc.png)'); \$b=[Drawing.Bitmap]::FromFile('$(cygpath -w shots/cc_ref_name.png)'); \$d=0; for(\$x=0;\$x -lt 260;\$x+=4){for(\$y=0;\$y -lt 40;\$y+=4){\$d+=[math]::Abs(\$a.GetPixel(1270+\$x,656+\$y).R-\$b.GetPixel(\$x,\$y).R)}}; \$d")
  [ "$D" -lt 3000 ] && { echo "preset found after $i"; break; }
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1262 676" >/dev/null; sleep 2
done
