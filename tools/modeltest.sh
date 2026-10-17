#!/bin/sh
# Own weapon model in game: roll tier-1 gear until WPN_SM_DuskBlade drops, equip it (shot: in hand / drawn in combat
# stance), drop a second one on the ground (shot). Windowed test env; the game stays open (KEEP) – close with CLOSE=1.
#   sh tools/modeltest.sh [statsId] [tier]
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
ST=${1:-WPN_SM_DuskBlade}; T=${2:-1}
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,6) return 'P'" >/dev/null
DEF='function ROLLONE(st, tier) local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) for try=1,60 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,6,h) local found=nil for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do if not found and Ext.GetItem(it).StatsId==st then found=it Osi.NRD_ItemSetIdentified(it,1) Osi.ItemToInventory(it,h,-1,0,0) end end Osi.ItemRemove(bag) if found then return found end end return nil end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
WAIT=10 KEEP=1 sh tools/gamelua.sh "local a=ROLLONE('$ST',$T) local b=ROLLONE('$ST',$T) if a then Osi.CharacterEquipItem(h,a) end if b then local x,y,z=Osi.GetPosition(h) Osi.ItemMoveToPosition(b,x+1.5,y,z+1.0,10,0,'',0) end local w=Osi.CharacterGetEquippedItem(h,'Weapon') return 'MODEL weapon '..tostring(w and Ext.GetItem(w).StatsId)..' ground '..tostring(b~=nil)"
sleep 3
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/model_hand.png -Scale 0.5 >/dev/null
KEEP=1 sh tools/gamelua.sh "Osi.CharacterSetFightMode(h,1,1) return 'fight'" >/dev/null
sleep 3
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/model_drawn.png -Scale 0.5 >/dev/null
if [ -n "$CLOSE" ]; then taskkill //IM EoCApp.exe //F >/dev/null 2>&1; powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null; fi
