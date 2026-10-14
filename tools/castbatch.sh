#!/bin/sh
# Cast a list of class skills in game and capture each as a frame burst (tools/castshots.ps1), windowed test env.
#   sh tools/castbatch.sh <out-name> <frames> <interval-ms> <skill> [<skill> ...]
# Needs a built pak. Gives the hero a few shadows first (Sacrifice needs one). Closes the game and restores settings.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
OUT=$1; FR=$2; IV=$3; shift 3
SKILLS=$(echo "$@" | tr ' ' ',')
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
(cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 50
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1162 340" >/dev/null; sleep 50
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
sh tools/cmd.sh "learn" 2 >/dev/null
sh tools/cmd.sh "lua $S pcall(Osi.DialogRequestStop,h) Osi.CharacterLevelUpTo(h,10) Osi.CharacterAddAbility(h,'Summoning',5) return 'p'" 4 >/dev/null
sh tools/cmd.sh "army" 6 >/dev/null
powershell -NoProfile -ExecutionPolicy Bypass -File tools/castshots.ps1 -Skills "$SKILLS" -Frames $FR -Interval $IV -Out "shots/$OUT.png" | tail -1
grep -a "error" "$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt" | tail -3
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
