#!/bin/sh
# Look at status visuals on the hero (tools/fxshots.ps1 -Status), windowed test env, game closed after.
#   sh tools/statuslook.sh <out-name> <frames> <STATUS> [<STATUS> ...]
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
OUT=$1; FR=$2; shift 2
ST=$(echo "$@" | tr ' ' ',')
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
(cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 50
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1162 340" >/dev/null; sleep 50
sh tools/cmd.sh "lua pcall(Osi.DialogRequestStop,Osi.CharacterGetHostCharacter()) return 'ok'" 3 >/dev/null
powershell -NoProfile -ExecutionPolicy Bypass -File tools/fxshots.ps1 -Status "$ST" -Frames $FR -Out "shots/$OUT.png" | tail -1
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
