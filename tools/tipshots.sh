#!/bin/sh
# Status tooltips in a running game: each status goes alone on the hero (other mod statuses with an icon are taken
# off), the cursor hovers the status slots by the portrait, frames shots/tip_<LANG>_<STATUS>_<slot>.png.
#   sh tools/tipshots.sh <lang-tag> STATUS [STATUS ...]     e.g. sh tools/tipshots.sh en SMSET_SWARM_2 SM_LANTERN
# The text of a status tooltip is the same on any carrier: the shadow's _S statuses and the bosses' ones are shown
# on the hero. Look at every frame: the right one has the tooltip of that status. SM.KeepPaused: Keep.lua does not put
# the cleared set statuses back meanwhile.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
TAG=$1; shift
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
CLR="for _,st in ipairs(Ext.GetCharacter(h):GetStatuses()) do if string.find(st,'^SMSET_') or st=='SM_LANTERN' or st=='SM_BROOD' then Osi.RemoveStatus(h,st) end end"
sh tools/cmd.sh "lua $S SM.KeepPaused=true pcall(Osi.DialogRequestStop,h) return 'tip start'" 2 >/dev/null
for ST in "$@"; do
  sh tools/cmd.sh "lua $S $CLR Osi.ApplyStatus(h,'$ST',-1.0,1,h) return 'tip $ST '..tostring(Osi.HasActiveStatus(h,'$ST'))" 3 | grep -a "tip $ST" | tail -1
  for X in ${SLOTS:-108 140 172 204}; do
    sh tools/drivet.sh focus "move $((X - 4)) 30" "move $X 30"; sleep 1.5
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 "shots/tip_${TAG}_${ST}_$X.png" >/dev/null
  done
  sh tools/drivet.sh focus "move 1000 600"
done
sh tools/cmd.sh "lua $S $CLR SM.KeepPaused=nil SM.RefreshSets(h, true) return 'tip done'" 2 | grep -a "tip done"
