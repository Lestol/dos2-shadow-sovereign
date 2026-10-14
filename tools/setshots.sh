#!/bin/sh
# In a running game: the four armour sets on the hero one after another, camera pulled in, shots/nx2_set_<KEY>.png.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
WD="/c/Users/Daniil/.claude/plugins/cache/universal-modder/universal-modder/5ba8150e27b4/um/ps1/WinDrive.ps1"
[ -n "$CLOSE_TRADE" ] && { powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1194 20" >/dev/null; sleep 2; }
sh tools/cmd.sh "lua $S if M then Osi.RemoveTemporaryCharacter(M) end for _,s in ipairs({'Helmet','Breast','Gloves','Leggings','Boots'}) do local it=Osi.CharacterGetEquippedItem(h,s) if it then Osi.ItemToInventory(it,h,-1,0,0) end end return 'r'" 3 >/dev/null
DEF='function TRYSET(key, tier) local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter() local set for _,s in ipairs(SM.Sets) do if s.Key==key then set=s end end local want={} for _,p in ipairs(set.Pieces) do want[p]=true end local got={} local n=0 local x,y,z=Osi.GetPosition(h) for try=1,25 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,13,h) for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do local st=Ext.GetItem(it).StatsId if want[st] and not got[st] then got[st]=true n=n+1 Osi.NRD_ItemSetIdentified(it,1) Osi.ItemToInventory(it,h,-1,0,0) Osi.CharacterEquipItem(h,it) end end Osi.ItemRemove(bag) if n>=5 then break end end return n end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
printf "focus\nmove 800 420\nwheel 1200\nsleep 300\nwheel 1200\n" | powershell -NoProfile -ExecutionPolicy Bypass -File "$WD" -Proc EoCApp >/dev/null
for kt in DUSK:1 CRIMSON:2 SWARM:3 SOVEREIGN:4; do
  K=${kt%:*}; T=${kt#*:}
  sh tools/cmd.sh "lua $S return 'SET $K '..TRYSET('$K',$T)" 12 | grep -a "SET $K" | tail -1
  sleep 5; powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 "shots/nx2_set_$K.png" >/dev/null
done
