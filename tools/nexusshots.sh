#!/bin/sh
# Screenshots for the Nexus page, English game UI: hero at level 13 in the full Shadow Sovereign set, a bound army,
# the Shadow Army summon, a fight against four enemies, Shadow Collapse and Eclipse. Full-size frames shots/nx_*.png.
# The game language is switched to English for the run and set back to what it was at the end; the game is closed.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
G="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/Data/Localization/language.lsx"
cp "$G" backups/language.lsx.before_nexusshots
sed -i 's|<attribute id="Value" value="[A-Za-z]*" type="20" />|<attribute id="Value" value="English" type="20" />|' "$G"
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3
sh tools/gamestart.sh || { cp backups/language.lsx.before_nexusshots "$G"; exit 1; }
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
HUM=7212fd4c-a5ec-42ef-b637-9b1d72da5656; ELF=04866ad8-3d06-444c-8596-6bb609de0e50; WOLF=1e024c1e-45be-4492-bcaf-39a47f20e682
shot() { powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 "shots/nx_$1.png" >/dev/null; }
sh tools/cmd.sh "learn" 2 >/dev/null
sh tools/cmd.sh "lua $S pcall(Osi.DialogRequestStop,h) Osi.CharacterLevelUpTo(h,13) Osi.CharacterAddAbility(h,'Summoning',8) Osi.CharacterAddSourcePoints(h,3) return 'p'" 4 >/dev/null
# Full Shadow Sovereign set (tier 4 gear treasure, rolled until each piece drops).
DEF='function ROLLONE(st) local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) for try=1,80 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T4",13,h) local found=nil for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do if not found and Ext.GetItem(it).StatsId==st then found=it Osi.NRD_ItemSetIdentified(it,1) Osi.ItemToInventory(it,h,-1,0,0) end end Osi.ItemRemove(bag) if found then return found end end return nil end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
sh tools/cmd.sh "lua $S local n=0 for _,st in ipairs({'ARM_SM_MonarchCrown','ARM_SM_MonarchCloak','ARM_SM_CommanderGloves','ARM_SM_MonarchLegs','ARM_SM_ShadowStep','WPN_SM_DragonStaff'}) do local it=ROLLONE(st) if it then Osi.CharacterEquipItem(h,it) n=n+1 end end return 'SET '..n" 20 | grep -a "SET " | tail -1
for T in $HUM $ELF $WOLF $HUM $ELF $WOLF $HUM $ELF; do sh tools/cmd.sh "corpse $T 4" 3 >/dev/null; sh tools/cmd.sh "arise" 4 >/dev/null; done
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'd'" 5 >/dev/null; sleep 3
shot hero
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_ShadowArmy',h,1,1,1) return 'a'" 1 >/dev/null
for i in 1 2 3 4 5; do shot "summon_$i"; sleep 0.3; done
sleep 3; shot army
# Fight: four level 13 humans across the beach.
sh tools/cmd.sh "lua $S local x,y,z=Osi.GetPosition(h) EN={} for i=1,4 do local vx,vy,vz=Osi.FindValidPosition(x+8,y,z+(i-2.5)*2.5,5,h) EN[i]=Osi.CharacterCreateAtPosition(vx or x,vy or y,vz or z,'$HUM',0) Osi.CharacterLevelUpTo(EN[i],13) Osi.SetFaction(EN[i],'Evil NPC') end Osi.EnterCombat(EN[1],h) return 'FIGHT'" 4 >/dev/null
sleep 4; shot fight_start
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Target_SM_ShadowCollapse',EN[2],1,1,1) return 'c'" 1 >/dev/null
for i in 1 2 3; do sleep 0.6; shot "collapse_$i"; done
sleep 4
sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_Eclipse',h,1,1,1) return 'e'" 1 >/dev/null
for i in 1 2 3; do sleep 0.8; shot "eclipse_$i"; done
# End the hero's turn a few times and catch the shadows at work.
for r in 1 2 3; do
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1110 816" >/dev/null
  for i in 1 2 3 4; do sleep 2.5; shot "battle_${r}_$i"; done
done
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
cp backups/language.lsx.before_nexusshots "$G"
ls shots/nx_*.png | grep -v small | wc -l
