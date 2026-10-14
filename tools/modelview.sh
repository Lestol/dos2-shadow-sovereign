#!/bin/sh
# Close look at an own weapon model in game (no restart if the game runs): shadows dismissed, armour off, the weapon
# equipped and a second one on the ground, camera zoomed in. Shots: shots/mv_sheathed.png, shots/mv_drawn.png.
#   sh tools/modelview.sh [statsId] [tier]
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
ST=${1:-WPN_SM_DuskBlade}; T=${2:-1}
WD="/c/Users/Daniil/.claude/plugins/cache/universal-modder/universal-modder/5ba8150e27b4/um/ps1/WinDrive.ps1"
DEF='function ROLLONE(st, tier) local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) for try=1,60 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,6,h) local found=nil for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do if not found and Ext.GetItem(it).StatsId==st then found=it Osi.NRD_ItemSetIdentified(it,1) Osi.ItemToInventory(it,h,-1,0,0) end end Osi.ItemRemove(bag) if found then return found end end return nil end'
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,6) return 'P'" >/dev/null
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
KEEP=1 WAIT=10 sh tools/gamelua.sh "Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) for _,s in ipairs({'Helmet','Breast','Gloves','Leggings','Boots','Shield'}) do local it=Osi.CharacterGetEquippedItem(h,s) if it then Osi.ItemToInventory(it,h,-1,0,0) end end local a=ROLLONE('$ST',$T) local b=ROLLONE('$ST',$T) if a then Osi.CharacterEquipItem(h,a) end if b then local x,y,z=Osi.GetPosition(h) Osi.ItemMoveToPosition(b,x+1.2,y,z+0.8,10,0,'',0) end Osi.CharacterSetFightMode(h,0,1) local w=Osi.CharacterGetEquippedItem(h,'Weapon') return 'MV weapon '..tostring(w and Ext.GetItem(w).StatsId)" | grep -a "MV "
sleep 3
printf 'focus\nmove 800 450\nwheel 1200\nsleep 300\nwheel 1200\n' | powershell -NoProfile -ExecutionPolicy Bypass -File "$WD" -Proc EoCApp >/dev/null
sleep 2
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/mv_sheathed.png -Scale 0.5 >/dev/null
KEEP=1 sh tools/gamelua.sh "Osi.CharacterSetFightMode(h,1,1) return 'f'" >/dev/null
sleep 3
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/mv_drawn.png -Scale 0.5 >/dev/null
powershell -NoProfile -ExecutionPolicy Bypass -File tools/montage.ps1 -Out shots/mv.png -Cols 2 -Width 800 shots/mv_sheathed_small.png shots/mv_drawn_small.png | tail -1
