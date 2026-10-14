#!/bin/sh
# Class shields in game: roll the gear tables of all tiers until every shield drops, report their armour, equip the
# tier-4 shield next to a one-handed class weapon, close-up shot shots/shield.png. Windowed test env, game closed after.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,13) return 'P'" >/dev/null
DEF='function ROLL(tier, want) local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) local got={} for try=1,40 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,13,h) for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do local i=Ext.GetItem(it) if string.find(i.StatsId,want,1,true) and not got[i.StatsId] then got[i.StatsId]=it Osi.NRD_ItemSetIdentified(it,1) Osi.ItemToInventory(it,h,-1,0,0) end end Osi.ItemRemove(bag) end return got end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
for t in 1 2 3 4; do
  WAIT=10 KEEP=1 sh tools/gamelua.sh "local g=ROLL($t,'Shield') local o={} for st,it in pairs(g) do local s=Ext.GetItem(it).Stats o[#o+1]=st..' '..tostring(s.ArmorValue)..'/'..tostring(s.MagicArmorValue) end return 'T$t '..table.concat(o,' | ')"
done
WAIT=10 KEEP=1 sh tools/gamelua.sh "local g=ROLL(4,'FirstBlade') local sh=nil for _,it in ipairs(Ext.GetCharacter(h):GetInventoryItems()) do if Ext.GetItem(it).StatsId=='WPN_SM_SovereignShield' then sh=it end end for _,it in pairs(g) do Osi.CharacterEquipItem(h,it) end if sh then Osi.CharacterEquipItem(h,sh) end return 'EQ'"
sleep 3
KEEP=1 sh tools/gamelua.sh "local s=Osi.CharacterGetEquippedItem(h,'Shield') local w=Osi.CharacterGetEquippedItem(h,'Weapon') return 'SLOTS shield '..tostring(s and Ext.GetItem(s).StatsId)..' weapon '..tostring(w and Ext.GetItem(w).StatsId)"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/shield.png -Scale 0.5 >/dev/null
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
