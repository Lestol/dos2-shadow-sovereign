#!/bin/sh
# usage: fight.sh "<corpse templates>" <focusIndex> [extra lua before fight]
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
L="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt"
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
HUMAN=7212fd4c-a5ec-42ef-b637-9b1d72da5656
FI=${2:-2}
if ! tasklist | grep -qi EoCApp; then
  (cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 45
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1162 340" >/dev/null; sleep 50
  sh tools/cmd.sh "learn" 2 >/dev/null
  sh tools/cmd.sh "lua $S pcall(Osi.DialogRequestStop,h) Osi.CharacterLevelUpTo(h,6) Osi.CharacterAddAbility(h,'Summoning',3) return 'p'" 4 >/dev/null
  for T in $1; do sh tools/cmd.sh "corpse $T 4" 3 >/dev/null; sh tools/cmd.sh "arise" 4 >/dev/null; done
  sh tools/cmd.sh "lua $S Osi.CharacterUseSkill(h,'Shout_SM_Dismiss',h,1,1,1) return 'd'" 4 >/dev/null
  sh tools/cmd.sh "army" 8 | grep -a -o "summoned [A-Z]*" | sort | uniq -c
fi
sh tools/cmd.sh "lua $S local x,y,z=Osi.GetPosition(h) EN={} for i=1,3 do local vx,vy,vz=Osi.FindValidPosition(x+7,y,z+(i-2)*3,5,h) EN[i]=Osi.CharacterCreateAtPosition(vx or x,vy or y,vz or z,'$HUMAN',0) Osi.CharacterLevelUpTo(EN[i],8) Osi.SetFaction(EN[i],'Evil NPC') end $3 Osi.EnterCombat(EN[1],h) return 'FIGHT focus '..string.sub(EN[$FI],1,8)..' all '..string.sub(EN[1],1,8)..' '..string.sub(EN[2],1,8)..' '..string.sub(EN[3],1,8)..' live '..#SM.LiveShadows(h)" 4 | grep -a FIGHT | tail -1
N0=$(wc -l < "$L"); START=$(date +%s); LAST=""
while [ $(( $(date +%s) - START )) -lt ${FIGHT_SECS:-150} ]; do
  T=$(grep -a -c "TURN START" "$L")
  if [ "$T" != "$LAST" ] && grep -a "TURN START" "$L" | tail -1 | grep -q "Красный\|SMTest"; then
    LAST=$T
    sh tools/cmd.sh "lua $S ${HERO_LUA:-if Osi.CharacterIsDead(EN[$FI])==0 then Osi.CharacterAttack(h,EN[$FI]) end} return 'h'" 2 >/dev/null
    sleep 7; powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1110 816" >/dev/null
  fi
  sleep 3
done
tail -n +$N0 "$L" | grep -a "\] AI \|AI error\|SNEAK\|GUARD\|KITE" | head -${SHOW:-16} | awk '{$1="";$2="";print}'
