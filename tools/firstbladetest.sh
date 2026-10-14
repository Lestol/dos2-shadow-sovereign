#!/bin/sh
# «Клинок первого Повелителя» in game: the blade grants «Казнь Повелителя», +10% damage, and the wielder's weapon hits
# crack armour (SM_SHATTERED) with 25% chance. Army dismissed; an immortal enemy dummy; the hero attacks it on each of
# his turns for FIGHT_SECS. Prints hits and shatters. Game closed after.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
L="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt"
HUMAN=7212fd4c-a5ec-42ef-b637-9b1d72da5656
if [ -z "$SKIP_SETUP" ]; then
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 4
KEEP=1 sh tools/gamelua.sh "Osi.CharacterLevelUpTo(h,13) Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'P'" >/dev/null
DEF='function ROLL(tier, want) local h=Osi.CharacterGetHostCharacter() local x,y,z=Osi.GetPosition(h) for try=1,60 do local bag=Osi.CreateItemTemplateAtPosition("244deb74-a42b-44b3-94b1-a7fe3620b98e",x,y-5,z) Osi.GenerateTreasure(bag,"ST_SM_Gear_T"..tier,13,h) local found=nil for _,it in ipairs(Ext.GetItem(bag):GetInventoryItems()) do if Ext.GetItem(it).StatsId==want then found=it end end if found then Osi.ItemToInventory(found,h,1,0,0) Osi.ItemRemove(bag) return found end Osi.ItemRemove(bag) end return nil end'
sh tools/cmd.sh "lua $DEF return 'def'" 3 >/dev/null
WAIT=8 KEEP=1 sh tools/gamelua.sh "FB=ROLL(4,'WPN_SM_FirstBlade') Osi.NRD_ItemSetIdentified(FB,1) Osi.CharacterRemoveSkill(h,'Target_SM_Execute') local b=Osi.CharacterHasSkill(h,'Target_SM_Execute') Osi.CharacterEquipItem(h,FB) return 'BLADE before-equip Execute='..b"
sleep 3
KEEP=1 sh tools/gamelua.sh "local w=Osi.CharacterGetEquippedItem(h,'Weapon') local d=Ext.GetItem(FB).Stats.DynamicStats[1] return 'BLADE equipped='..tostring(w==FB or (w and Ext.GetItem(w).StatsId=='WPN_SM_FirstBlade'))..' Execute='..Osi.CharacterHasSkill(h,'Target_SM_Execute')..' DamageBoost='..tostring(d.DamageBoost)"
fi
# counters: attacks by the hero and SM_SHATTERED landing on the dummy
sh tools/cmd.sh "lua local h=Osi.CharacterGetHostCharacter() HITS=0 SHAT=0 if not SMT_REG then SMT_REG=true Ext.RegisterOsirisListener('AttackedByObject',5,'after',function(def,owner,att) if string.sub(att,-36)==string.sub(h,-36) then HITS=HITS+1 end end) Ext.RegisterOsirisListener('CharacterStatusApplied',3,'after',function(c,s,src) if s=='SM_SHATTERED' then SHAT=SHAT+1 Osi.RemoveStatus(c,'SM_SHATTERED') end end) end local x,y,z=Osi.GetPosition(h) Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) local vx,vy,vz=Osi.FindValidPosition(x+2,y,z,4,h) DT=Osi.CharacterCreateAtPosition(vx or x+2,vy or y,vz or z,'$HUMAN',0) Osi.CharacterLevelUpTo(DT,13) Osi.SetFaction(DT,'Evil NPC') Osi.CharacterSetImmortal(DT,1) Osi.EnterCombat(DT,h) return 'FIGHT'" 4 >/dev/null
START=$(date +%s); LAST=""
while [ $(( $(date +%s) - START )) -lt ${FIGHT_SECS:-240} ]; do
  T=$(grep -a -c "TURN START" "$L")
  if [ "$T" != "$LAST" ] && grep -a "TURN START" "$L" | tail -1 | grep -q "Красный\|SMTest"; then
    LAST=$T
    for i in 1 2; do sh tools/cmd.sh "lua local h=Osi.CharacterGetHostCharacter() Osi.CharacterAttack(h,DT) return 'a'" 4 >/dev/null; done
    sleep 2; powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1110 816" >/dev/null
  fi
  sleep 3
done
sh tools/cmd.sh "lua return 'RESULT hero attacks '..HITS..' shatters '..SHAT" 3 | grep -a RESULT
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
