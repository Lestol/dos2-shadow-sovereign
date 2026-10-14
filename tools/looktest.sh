#!/bin/sh
# Gear set looks in game: for each set roll its tier's gear treasure until set pieces drop, equip them on the hero,
# take a close shot. shots/look_<KEY>.png. Windowed test env, game closed after.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
node tools/build.js 2>&1 | tail -1
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,13) return 'P'" >/dev/null
DEF='function TRYSET(key, tier) local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter() local set for _,s in ipairs(SM.Sets) do if s.Key==key then set=s end end local want={} for _,p in ipairs(set.Pieces) do want[p]=true end local got={} local n=0 local x,y,z=Osi.GetPosition(h) for try=1,25 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,13,h) for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do local st=Ext.GetItem(it).StatsId if want[st] and not got[st] then got[st]=true n=n+1 Osi.NRD_ItemSetIdentified(it,1) Osi.ItemToInventory(it,h,-1,0,0) Osi.CharacterEquipItem(h,it) end end Osi.ItemRemove(bag) if n>=5 then break end end return n end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
for kt in DUSK:1 CRIMSON:2 SWARM:3 SOVEREIGN:4; do
  K=${kt%:*}; T=${kt#*:}
  WAIT=8 KEEP=1 sh tools/gamelua.sh "local n=TRYSET('$K',$T) local o={} for _,s in ipairs(SM.Sets) do if Osi.HasActiveStatus(h,'SMSET_'..s.Key..'_LOOK')==1 then o[#o+1]=s.Key end end return 'SET $K pieces '..n..' look '..table.concat(o,',')"
  sleep 6
  KEEP=1 sh tools/gamelua.sh "local o={} for _,s in ipairs(SM.Sets) do if Osi.HasActiveStatus(h,'SMSET_'..s.Key..'_LOOK')==1 then o[#o+1]=s.Key end if Osi.HasActiveStatus(h,'SMSET_'..s.Key..'_FULL')==1 then o[#o+1]=s.Key..'(FULL)' end end return 'LOOK now '..table.concat(o,',')"
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/look_$K.png -Scale 0.5 >/dev/null
done
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
