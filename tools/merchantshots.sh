#!/bin/sh
# Screenshots of the shadow merchant spots (for "where is the merchant?" reports), step by step so every frame can be
# checked and the camera turned when something hides the merchant. Profile SMTest (map changes make autosaves).
#   sh tools/merchantshots.sh start              English UI, game up, fog of war off
#   sh tools/merchantshots.sh go <level>         FJ_FortJoy_Main | RC_Main | CoS_Main | ARX_Main
#   sh tools/merchantshots.sh visit <level> <n> [dx dz]  merchant turned to the camera, hero aside (default 3 0)
#   sh tools/merchantshots.sh rot <dx>           turn the camera (tools/camrot.ps1; 600 is about 90 degrees)
#   sh tools/merchantshots.sh hover <x> <y>      cursor on the merchant (window coords 1600x900): his name plate on top
#   sh tools/merchantshots.sh zoom <delta>       mouse wheel (120 = one notch; + closer)
#   sh tools/merchantshots.sh shot <name>        shots/<name>.png (game view)
#   sh tools/merchantshots.sh map <name>         open the map (M), shots/<name>.png, close it
#   sh tools/merchantshots.sh stop               close the game, language back, test env off
# Map triggers: MODLOG «Переходы между картами для тестов». Spots: src/Lua/Server/Merchants.lua SPOTS.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
G="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/Data/Localization/language.lsx"
ps1() { powershell -NoProfile -ExecutionPolicy Bypass -File "$@"; }
lua() { sh tools/cmd.sh "lua $1" "${2:-3}"; }
WD=$(ls -d /c/Users/Daniil/.claude/plugins/cache/universal-modder/universal-modder/*/um/ps1/WinDrive.ps1 | head -1)
drive() { printf "$1" | ps1 "$WD" -Proc EoCApp >/dev/null; }
H="local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()"
trigger() { case "$1" in
  FJ_FortJoy_Main) echo 06379d44-0770-4a28-9c0a-0bf9cb057f6a ;; RC_Main) echo e30fe0c4-9b40-4040-9670-e8edd53a34ce ;;
  CoS_Main) echo 8c00afb8-43af-4de7-953a-a7456f996a4c ;; ARX_Main) echo fb573f96-d837-0033-4143-3bf31d88ae49 ;; esac; }

case "$1" in
start)
  taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3
  [ -f backups/language.lsx.before_merchantshots ] || cp "$G" backups/language.lsx.before_merchantshots
  sed -i 's|<attribute id="Value" value="[A-Za-z]*" type="20" />|<attribute id="Value" value="English" type="20" />|' "$G"
  sh tools/intest.sh listeners_once >/dev/null || { echo "game did not come up"; exit 2; }
  lua "Osi.ShroudRender(0) return 'shroud off'" 2 | grep -a "shroud" | tail -1 ;;
go)
  LEVEL="$2"; tp() { lua "$H pcall(Osi.DialogRequestStop,h) Osi.CharacterTeleportPartiesToTrigger('$(trigger "$LEVEL")','') return 'go $LEVEL'" 2 | grep -a "\] go " | tail -1; }
  tp; i=0; retried=0
  until lua "$H return 'region '..tostring(Osi.GetRegion(h))" 3 | grep -aq "region $2"; do
    i=$((i + 1))
    tasklist | grep -qi EoCApp || { echo "game exited during go $2"; exit 2; }
    # no map change in about 15 s: the teleport command was lost, send it once more
    [ $i -eq 5 ] && [ $retried -eq 0 ] && { retried=1; echo "teleport repeated"; tp; }
    [ $i -gt 60 ] && { echo "did not reach $2"; exit 1; }
  done
  sleep 15
  lua "$H pcall(Osi.DialogRequestStop,h) Osi.ShroudRender(0) return 'arrived $2'" 2 | grep -a "arrived" | tail -1 ;;
visit)  # the hero first stands south of the merchant (the camera side of the default north-up view), the merchant
  # turns to him and keeps facing the camera; then the hero steps aside (dx dz) so he does not cover the merchant
  lua "$H local m=(SM.Vars().Merchants or {})['$2'] m=m and m[$3] if m==nil then return 'visit none' end local x,y,z=Osi.GetPosition(m) local vx,vy,vz=Osi.FindValidPosition(x,y,z-3,2,h) Osi.TeleportToPosition(h,vx or x,vy or y,vz or z,'',0,0) pcall(Osi.DialogRequestStop,h) return string.format('visit $2 #$3 at %.1f,%.1f,%.1f', x, y, z)" 4 | grep -a "\] visit" | tail -1
  sleep 2
  lua "$H local m=SM.Vars().Merchants['$2'][$3] Osi.CharacterLookAt(m,h,1) return 'look'" 2 >/dev/null; sleep 1
  lua "$H local m=SM.Vars().Merchants['$2'][$3] local x,y,z=Osi.GetPosition(m) local vx,vy,vz=Osi.FindValidPosition(x+(${4:-3}),y,z+(${5:-0}),3,h) Osi.TeleportToPosition(h,vx or x,vy or y,vz or z,'',0,0) return 'aside'" 3 >/dev/null ;;
hover)  # cursor on the merchant: his name plate shows at the top of the screen
  drive "focus\nmove $2 $3\nsleep 1200\n" ;;
rot)
  ps1 tools/camrot.ps1 -Dx "$2" ;;
zoom)
  drive "focus\nmove 800 420\nwheel $2\nsleep 500\nmove 1770 150\n" ;;
shot)
  ps1 tools/shot.ps1 "shots/$2.png" -Scale "${SHOT_SCALE:-0.75}" >/dev/null; echo "shot $2" ;;
map)
  # zoomed out three steps (the "-" button) so the whole region shows around the hero's marker
  drive "focus\nmove 1770 150\nkey 0x4D\nsleep 1500\nmove 800 480\nwheel -360\nsleep 600\nwheel -360\nsleep 600\nwheel -360\nsleep 600\nwheel -360\nsleep 600\nmove 1500 880\nsleep 500\n"; ps1 tools/shot.ps1 "shots/$2.png" -Scale "${SHOT_SCALE:-0.75}" >/dev/null
  drive "focus\nkey 0x4D\nsleep 600\n"; echo "map $2" ;;
stop)
  taskkill //IM EoCApp.exe //F >/dev/null 2>&1
  [ -f backups/language.lsx.before_merchantshots ] && cp backups/language.lsx.before_merchantshots "$G" && rm backups/language.lsx.before_merchantshots
  ps1 tools/testenv.ps1 off >/dev/null; echo "stopped" ;;
*) sed -n 2,12p "$0" ;;
esac
