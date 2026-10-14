#!/bin/sh
# New ultimates in game: «Теневой обвал» on 3 enemies (+ a shadow in the area) and «Затмение» next to them.
# Windowed test env on, game closed and user settings back at the end.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
(cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 50
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1162 340" >/dev/null; sleep 50
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
HUM=7212fd4c-a5ec-42ef-b637-9b1d72da5656
sh tools/cmd.sh "learn" 2 >/dev/null
sh tools/cmd.sh "lua $S pcall(Osi.DialogRequestStop,h) Osi.CharacterLevelUpTo(h,10) Osi.CharacterAddAbility(h,'Summoning',5) Osi.CharacterAddSourcePoints(h,3) return 'p'" 4 >/dev/null
sh tools/cmd.sh "lua $S local x,y,z=Osi.GetPosition(h) EN={} for i=1,3 do local vx,vy,vz=Osi.FindValidPosition(x+7,y,z+(i-2)*1.5,4,h) EN[i]=Osi.CharacterCreateAtPosition(vx or x,vy or y,vz or z,'$HUM',0) Osi.CharacterLevelUpTo(EN[i],10) Osi.SetFaction(EN[i],'Evil NPC') Osi.ApplyStatus(EN[i],'SM_HOLD',-1.0,1,EN[i]) end local hp={} for i=1,3 do hp[i]=math.floor(Osi.CharacterGetHitpointsPercentage(EN[i])) end return 'SETUP sp '..Osi.CharacterGetSourcePoints(h)..' hp '..table.concat(hp,',')" 4 | grep -a SETUP | tail -1
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Target_SM_ShadowCollapse',EN[2],1,1,1) return 'cast'" 6 >/dev/null
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/ult_collapse.png -Scale 0.5 >/dev/null
sh tools/cmd.sh "lua $S local o={} for i=1,3 do o[i]=math.floor(Osi.CharacterGetHitpointsPercentage(EN[i]))..'%'..(Osi.HasActiveStatus(EN[i],'SM_SHATTERED')==1 and 'S' or '')..(Osi.HasActiveStatus(EN[i],'KNOCKED_DOWN')==1 and 'K' or '') end return 'COLLAPSE '..table.concat(o,' ')..' sp '..Osi.CharacterGetSourcePoints(h)" 3 | grep -a COLLAPSE | tail -1
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_Eclipse',h,1,1,1) return 'cast'" 6 >/dev/null
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/ult_eclipse.png -Scale 0.5 >/dev/null
sh tools/cmd.sh "lua $S local o={} for i=1,3 do o[i]=Osi.HasActiveStatus(EN[i],'BLIND') end return 'ECLIPSE blind '..table.concat(o,',')..' self '..Osi.HasActiveStatus(h,'SM_ECLIPSE')" 3 | grep -a ECLIPSE | tail -1
grep -a "Eclipse blinded\|error" "$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt" | tail -3
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
