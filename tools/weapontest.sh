#!/bin/sh
# Class weapons in game: for each "tier:StatsId" roll it from ST_SM_Gear_T<tier> (proves the shops can sell it),
# identify, equip (hero at level 13), report slot, two-handedness and damage; shot shots/weapon_<StatsId>.png.
#   sh tools/weapontest.sh 1:WPN_SM_DuskBlade 3:WPN_SM_DemonGreatsword ...
# Notes: CharacterEquipItem silently ignores unidentified items and items above the character's level.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,13) return 'P'" >/dev/null
DEF='function ROLL(tier, want) local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) for try=1,60 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,13,h) local found=nil for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do if Ext.GetItem(it).StatsId==want then found=it end end if found then Osi.ItemToInventory(found,h,1,0,0) Osi.ItemRemove(bag) return found end Osi.ItemRemove(bag) end return nil end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
for arg in "$@"; do
  T=${arg%%:*}; ID=${arg#*:}
  WAIT=8 KEEP=1 sh tools/gamelua.sh "W=ROLL($T,'$ID') if W then Osi.NRD_ItemSetIdentified(W,1) Osi.CharacterEquipItem(h,W) end return 'rolled $ID '..tostring(W)" >/dev/null
  sleep 3
  KEEP=1 sh tools/gamelua.sh "local w=Osi.CharacterGetEquippedItem(h,'Weapon') local s=Osi.CharacterGetEquippedItem(h,'Shield') local st=W and Ext.GetItem(W).Stats local d=st and st.DynamicStats[1] return 'WEAPON $ID equipped='..tostring(w and Ext.GetItem(w).StatsId=='$ID')..' 2H='..tostring(st and st.IsTwoHanded)..' offhand='..tostring(s and Ext.GetItem(s).StatsId)..' dmg='..tostring(d and d.MinDamage)..'-'..tostring(d and d.MaxDamage)"
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 "shots/weapon_$ID.png" -Scale 0.5 >/dev/null
done
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
