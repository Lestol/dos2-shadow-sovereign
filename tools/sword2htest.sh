#!/bin/sh
# Two-handed class swords in game: roll them from the gear tables (tier 2 and 4), report damage and slots, check the
# skill granted by «Разлом бездны», shots shots/sword2h_abyss.png and shots/sword2h_exec.png. Game closed after.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,13) return 'P'" >/dev/null
DEF='function ROLL(tier, want) local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) for try=1,60 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,13,h) local found=nil for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do if Ext.GetItem(it).StatsId==want then found=it end end if found then Osi.NRD_ItemSetIdentified(found,1) Osi.ItemToInventory(found,h,1,0,0) Osi.ItemRemove(bag) return found end Osi.ItemRemove(bag) end return nil end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
WAIT=10 KEEP=1 sh tools/gamelua.sh "EX=ROLL(2,'WPN_SM_ExecutionerSword') AB=ROLL(4,'WPN_SM_AbyssRift') local function d(it) if not it then return 'nil' end local s=Ext.GetItem(it).Stats return s.Name..' 2H='..tostring(s.IsTwoHanded)..' dmg '..tostring(s.DynamicStats[1].MinDamage)..'-'..tostring(s.DynamicStats[1].MaxDamage) end return 'ROLLED '..d(EX)..' | '..d(AB)"
WAIT=4 KEEP=1 sh tools/gamelua.sh "Osi.CharacterEquipItem(h,AB) return 'EQ'"
sleep 3
KEEP=1 sh tools/gamelua.sh "local w=Osi.CharacterGetEquippedItem(h,'Weapon') local s=Osi.CharacterGetEquippedItem(h,'Shield') return 'ABYSS weapon '..tostring(w and Ext.GetItem(w).StatsId)..' shield '..tostring(s and Ext.GetItem(s).StatsId)..' skill '..Osi.CharacterHasSkill(h,'Target_SM_ArmorBreak')"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/sword2h_abyss.png -Scale 0.5 >/dev/null
WAIT=4 KEEP=1 sh tools/gamelua.sh "Osi.CharacterEquipItem(h,EX) return 'EQ2'"
sleep 3
KEEP=1 sh tools/gamelua.sh "local w=Osi.CharacterGetEquippedItem(h,'Weapon') return 'EXEC weapon '..tostring(w and Ext.GetItem(w).StatsId)"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/sword2h_exec.png -Scale 0.5 >/dev/null
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
