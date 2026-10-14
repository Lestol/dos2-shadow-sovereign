#!/bin/sh
# More Nexus frames, English UI: a Shadow Merchant's trade window, the four armour sets on the hero (close camera),
# a battle with the camera pulled in. shots/nx2_*.png. Language set back and the game closed at the end.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
G="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/Data/Localization/language.lsx"
WD="/c/Users/Daniil/.claude/plugins/cache/universal-modder/universal-modder/5ba8150e27b4/um/ps1/WinDrive.ps1"
cp "$G" backups/language.lsx.before_nexusshots
sed -i 's|<attribute id="Value" value="[A-Za-z]*" type="20" />|<attribute id="Value" value="English" type="20" />|' "$G"
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3
sh tools/gamestart.sh || { cp backups/language.lsx.before_nexusshots "$G"; exit 1; }
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
HUM=7212fd4c-a5ec-42ef-b637-9b1d72da5656; ELF=04866ad8-3d06-444c-8596-6bb609de0e50; WOLF=1e024c1e-45be-4492-bcaf-39a47f20e682
shot() { powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 "shots/nx2_$1.png" >/dev/null; }
zoom() { printf "focus\nmove 800 420\nwheel $1\nsleep 300\nwheel $1\n" | powershell -NoProfile -ExecutionPolicy Bypass -File "$WD" -Proc EoCApp >/dev/null; }
sh tools/cmd.sh "learn" 2 >/dev/null
sh tools/cmd.sh "lua $S pcall(Osi.DialogRequestStop,h) Osi.CharacterLevelUpTo(h,13) Osi.CharacterAddAbility(h,'Summoning',8) Osi.CharacterAddSourcePoints(h,3) return 'p'" 4 >/dev/null
# 1. Merchant trade window.
sh tools/cmd.sh "lua $S local x,y,z=Osi.GetPosition(h) M=SM.SpawnMerchant(4,x+2,y,z+1,h,true) local ok,err=pcall(Osi.ActivateTrade,h,M) return 'MERCHANT '..tostring(M)..' '..tostring(ok)..' '..tostring(err)" 4 | grep -a MERCHANT | tail -1
sleep 3; shot trade
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "key 0x1B" >/dev/null; sleep 1
sh tools/cmd.sh "lua $S if M then Osi.RemoveTemporaryCharacter(M) end return 'r'" 2 >/dev/null
# 2. The four sets, camera pulled in.
DEF='function TRYSET(key, tier) local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter() local set for _,s in ipairs(SM.Sets) do if s.Key==key then set=s end end local want={} for _,p in ipairs(set.Pieces) do want[p]=true end local got={} local n=0 local x,y,z=Osi.GetPosition(h) for try=1,25 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,13,h) for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do local st=Ext.GetItem(it).StatsId if want[st] and not got[st] then got[st]=true n=n+1 Osi.NRD_ItemSetIdentified(it,1) Osi.ItemToInventory(it,h,-1,0,0) Osi.CharacterEquipItem(h,it) end end Osi.ItemRemove(bag) if n>=5 then break end end return n end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
zoom 1200
for kt in DUSK:1 CRIMSON:2 SWARM:3 SOVEREIGN:4; do
  K=${kt%:*}; T=${kt#*:}
  sh tools/cmd.sh "lua $S return 'SET $K '..TRYSET('$K',$T)" 12 | grep -a "SET $K" | tail -1
  sleep 5; shot "set_$K"
done
zoom -1200
# 3. Army and a battle, camera pulled in after the fight starts.
for T in $HUM $ELF $WOLF $HUM $ELF $WOLF $HUM $ELF; do sh tools/cmd.sh "corpse $T 4" 3 >/dev/null; sh tools/cmd.sh "arise" 4 >/dev/null; done
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'd'" 5 >/dev/null; sleep 3
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_ShadowArmy',h,1,1,1) return 'a'" 6 >/dev/null; sleep 3
sh tools/cmd.sh "lua $S local x,y,z=Osi.GetPosition(h) EN={} for i=1,4 do local vx,vy,vz=Osi.FindValidPosition(x+6,y,z+(i-2.5)*2,5,h) EN[i]=Osi.CharacterCreateAtPosition(vx or x,vy or y,vz or z,'$HUM',0) Osi.CharacterLevelUpTo(EN[i],14) Osi.SetFaction(EN[i],'Evil NPC') end Osi.EnterCombat(EN[1],h) return 'FIGHT'" 4 >/dev/null
sleep 4; zoom 1200; sleep 1; shot battle_0
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Target_SM_CrushingGrip',EN[2],1,1,1) return 'c'" 1 >/dev/null
for i in 1 2; do sleep 0.7; shot "grip_$i"; done
sleep 3
for r in 1 2; do
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1110 816" >/dev/null
  for i in 1 2 3 4 5; do sleep 2; zoom 600; shot "battle_${r}_$i"; done
done
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
cp backups/language.lsx.before_nexusshots "$G"
ls shots/nx2_*.png | grep -v small | wc -l
