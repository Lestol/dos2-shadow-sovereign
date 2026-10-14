#!/bin/sh
# «Смотр войска» end to end: army of 5, all dismissed, open the menu, pick line 2 (summon), menu reopens, pick 2 again
# (dismiss). Screens: shots/menu_a.png (open), menu_b.png (after summon, reopened), menu_c.png (after dismiss).
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
L="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt"
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
node tools/build.js 2>&1 | tail -1
HUM=7212fd4c-a5ec-42ef-b637-9b1d72da5656; ELF=04866ad8-3d06-444c-8596-6bb609de0e50; WOLF=1e024c1e-45be-4492-bcaf-39a47f20e682
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,6) Osi.CharacterAddAbility(h,'Summoning',3) return 'P'" >/dev/null
sh tools/cmd.sh "learn" 2 >/dev/null
for T in $HUM $ELF $WOLF $HUM $ELF; do sh tools/cmd.sh "corpse $T 4" 3 >/dev/null; sh tools/cmd.sh "arise" 4 >/dev/null; done
KEEP=1 WAIT=5 sh tools/gamelua.sh "Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'D'" "Osi.CharacterUseSkill(h,'Shout_SM_ArmyMenu',h,1,1,1) return 'M'" >/dev/null
sleep 2; powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/menu_a.png -Scale 0.5 >/dev/null
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "scanmode on" "key 0x32" >/dev/null; sleep 3
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/menu_b.png -Scale 0.5 >/dev/null
KEEP=1 sh tools/gamelua.sh "return 'LIVE after pick '..#SM.LiveShadows(h)"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "scanmode on" "key 0x32" >/dev/null; sleep 3
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/menu_c.png -Scale 0.5 >/dev/null
KEEP=1 sh tools/gamelua.sh "return 'LIVE after 2nd pick '..#SM.LiveShadows(h)"
grep -a "army menu error" "$L" | tail -2
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
