#!/bin/sh
# Preview vanilla effect candidates recoloured into a palette, in game, as one labelled sheet.
#   sh tools/fxcandidates.sh <out-name> <palette> <effect> [<effect> ...]
# Builds with FX_PREVIEW (forged as SM_FX_P_<i>), runs the game windowed (testenv), loops each effect in front of the
# hero (tools/fxpreview.ps1), then closes the game and restores the user's settings. Rebuild normally afterwards.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
OUT=$1; PAL=$2; shift 2
LIST=""; IDS=""; i=0
for e in "$@"; do LIST="$LIST${LIST:+,}$e@$PAL"; IDS="$IDS${IDS:+,}SM_FX_P_$i"; i=$((i+1)); done
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
FX_PREVIEW="$LIST" node tools/build.js 2>&1 | tail -1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
(cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 50
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1162 340" >/dev/null; sleep 50
sh tools/cmd.sh "lua pcall(Osi.DialogRequestStop,Osi.CharacterGetHostCharacter()) return 'ok'" 3 >/dev/null
powershell -NoProfile -ExecutionPolicy Bypass -File tools/fxpreview.ps1 -Fx "$IDS" -Frames 1 -Out "shots/$OUT.png" | tail -1
i=0; for e in "$@"; do echo "SM_FX_P_$i = $e"; i=$((i+1)); done
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
