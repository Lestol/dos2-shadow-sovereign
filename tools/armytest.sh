#!/bin/sh
# Mass-summon look test: 8 corpses → army → dismiss → cast Shadow Army, 6 wide frames into shots/$1.png
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
N=${1:-army}
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 5
# Windowed 1600x900 + dev bridge; the user's own settings come back at the end (never launch fullscreen).
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
node tools/build.js 2>&1 | tail -1; node tests/run.js 2>&1 | tail -1
(cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 50
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1162 340" >/dev/null; sleep 50
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
HUM=7212fd4c-a5ec-42ef-b637-9b1d72da5656; ELF=04866ad8-3d06-444c-8596-6bb609de0e50; WOLF=1e024c1e-45be-4492-bcaf-39a47f20e682
sh tools/cmd.sh "learn" 2 >/dev/null
sh tools/cmd.sh "lua $S pcall(Osi.DialogRequestStop,h) Osi.CharacterLevelUpTo(h,6) Osi.CharacterAddAbility(h,'Summoning',8) return 'p'" 4 >/dev/null
for T in $HUM $ELF $WOLF $HUM $ELF $WOLF $HUM $ELF; do sh tools/cmd.sh "corpse $T 4" 3 >/dev/null; sh tools/cmd.sh "arise" 4 >/dev/null; done
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'd'" 5 >/dev/null; sleep 4
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_ShadowArmy',h,1,1,1) return 'a'" 1 >/dev/null
L=""; for i in 1 2 3 4 5 6 7 8; do powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/${N}_$i.png -Scale 0.35 >/dev/null; L="$L shots/${N}_${i}_small.png"; sleep 0.2; done
powershell -NoProfile -ExecutionPolicy Bypass -File tools/montage.ps1 -Out shots/$N.png -Cols 4 -Width 480 $L | tail -1
sh tools/cmd.sh "lua $S return 'LIVE '..#SM.LiveShadows(h)" 3 | grep -a LIVE | tail -1
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
