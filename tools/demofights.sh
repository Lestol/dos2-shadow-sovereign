#!/bin/sh
# Demo fights to watch live (Tests.lua demo_korvin, demo_nest – a show, not a regression): the story fights as a player
# meets them, at the real places. The game window shows the fight; frames go to shots/test_demo_*.png.
#   sh tools/demofights.sh [korvin|nest|all]     default all: Korvin in Fort Joy (level 4), then the nest (level 10)
#   BUILD=1 – build first; CLOSE=1 – close the game after; IMMORTAL=1 – the hero cannot die (for a show that must finish)
# Exit code: as tools/intest.sh (1 – a check failed, 2 – the game/map did not come up, 3 – a fight stalled).
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
WHAT=${1:-all}
[ -n "$BUILD" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3; node tools/build.js > logs/last_build.txt 2>&1 || { tail -20 logs/last_build.txt; exit 2; }; }
BUILD= CLOSE= sh tools/gamestart.sh | tail -1
# The map changes (Fort Joy <-> Reaper's Coast) make autosaves: the profile's latest save would become a mid-demo one at
# the arrival point, and every later test would load it (moving saves out does not help: Steam Cloud brings them back).
# At the end the save is made clean again and quick saved (tools/cleansave.sh, no backup): the clean one stays the latest.
resave() { tasklist | grep -qi EoCApp && { BUILD= CLOSE= NOBACKUP=1 sh tools/cleansave.sh | tail -1; }; }
trap 'resave; [ -n "$CLOSE" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null; }' EXIT
lua() { sh tools/cmd.sh "lua $1" "${2:-3}"; }
H="local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()"
lua "$H SM.DemoImmortal=$([ -n "$IMMORTAL" ] && echo true || echo nil) return 'demo immortal $IMMORTAL'" 2 >/dev/null
here() { lua "$H return 'region '..tostring(Osi.GetRegion(h))" 3 | grep -aq "region $1"; }
FAILED=0
# A fight takes 10-20 minutes: a long time limit; the stall watchdog stays (no log line for 2 min = stuck).
# the cursor off the scene: over a cloud or a character it shows a tooltip in every frame
run() { sh tools/drivet.sh focus "move 1770 150"; TEST_TIMEOUT=2400 STALL_SECS=120 BUILD= CLOSE= sh tools/intest.sh "$1" > "logs/$1.txt" 2>&1; r=$?; cat "logs/$1.txt"; [ $r -eq 3 ] && exit 3; [ $r -ne 0 ] && FAILED=1; return 0; }
if [ "$WHAT" = korvin ] || [ "$WHAT" = all ]; then
  here FJ_FortJoy_Main || BUILD= CLOSE= sh tools/merchantshots.sh go FJ_FortJoy_Main || exit 2
  run demo_korvin
fi
if [ "$WHAT" = nest ] || [ "$WHAT" = all ]; then
  here RC_Main || BUILD= CLOSE= sh tools/merchantshots.sh go RC_Main || exit 2
  run demo_nest
fi
echo; grep -ah "FIGHT OVER\|SUMMARY" logs/demo_korvin.txt logs/demo_nest.txt 2>/dev/null
[ $FAILED -eq 0 ] && echo "DEMO FIGHTS DONE" || echo "DEMO FIGHTS: SOME CHECKS FAILED"
exit $FAILED
