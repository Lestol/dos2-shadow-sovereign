#!/bin/sh
# A test across a load: test A -> quick save (F5) -> quick load (F8) -> test B -> quick save again (B leaves the state
# clean, the new F5 is the profile's latest save – the next run must not load A's leftovers).
#   sh tools/reloadtest.sh keep_reload_a keep_reload_b      BUILD=1 – build first; CLOSE=1 – close the game after
# Exit code: 1 a test failed, 2 the game/build/save/load did not come up, 3 a test stalled.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
A=$1; B=$2
[ -z "$A" ] || [ -z "$B" ] && { echo "usage: sh tools/reloadtest.sh <test A> <test B>"; exit 2; }
OD="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data"
LOG="$OD/ShadowSovereign_log.txt"
SAVES="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/PlayerProfiles/SMTest/Savegames/Story"
[ -n "$BUILD" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3; node tools/build.js > logs/last_build.txt 2>&1 || { tail -20 logs/last_build.txt; exit 2; }; tail -1 logs/last_build.txt; }
[ -n "$CLOSE" ] && trap 'taskkill //IM EoCApp.exe //F >/dev/null 2>&1; powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null' EXIT
FAILED=0
it() { BUILD= CLOSE= sh tools/intest.sh "$1"; r=$?; [ $r -eq 3 ] && exit 3; [ $r -eq 2 ] && exit 2; [ $r -ne 0 ] && FAILED=1; return 0; }
# Quick save: F5 (VK 0x74); done when a new .lsv appears in the profile's Story folder.
quicksave() { MARK=$(mktemp); sleep 1; sh tools/drivet.sh focus "key 0x74"
  i=0; until [ -n "$(find "$SAVES" -name '*.lsv' -newer "$MARK" 2>/dev/null | head -1)" ]; do
    i=$((i + 1)); [ $i -gt 60 ] && { rm -f "$MARK"; echo "QUICK SAVE DID NOT HAPPEN"; exit 2; }
    tasklist | grep -qi EoCApp || { sh tools/savecrash.sh; echo "GAME EXITED"; exit 2; }
    sleep 1
  done; rm -f "$MARK"; sleep 2; }
it "$A"
quicksave
# Quick load: F8 (VK 0x77); the log is rewritten on load – wait for a fresh "dev bridge on".
: > "$LOG"
sh tools/drivet.sh focus "key 0x77"
i=0; until grep -aq "dev bridge on" "$LOG" 2>/dev/null; do
  i=$((i + 1)); [ $i -gt 90 ] && { echo "QUICK LOAD DID NOT COME UP (no 'dev bridge on' in 3 min)"; exit 2; }
  tasklist | grep -qi EoCApp || { sh tools/savecrash.sh; echo "GAME EXITED"; exit 2; }
  [ $((i % 10)) -eq 0 ] && sh tools/drivet.sh focus "key 0x77"
  sleep 2
done
sh tools/cmd.sh "lua pcall(Osi.DialogRequestStop,Osi.CharacterGetHostCharacter()) return 'ok'" 2 >/dev/null
it "$B"
quicksave
[ $FAILED -eq 0 ] && echo "RELOAD ALL PASSED" || echo "RELOAD SOME TESTS FAILED"
exit $FAILED
