#!/bin/sh
# Act 2 tests at the real place (user 2026-10-21): the game up, the party on Reaper's Coast, then the nest tests there.
# Order: nest_egg_script -> act2_nest -> act2_crown -> act2_reload_a (fight left running) -> quick save (F5) + quick load (F8) -> act2_reload_b.
#   sh tools/act2test.sh            BUILD=1 – build first; CLOSE=1 – close the game after
# Exit code: 1 if any test failed (the later ones still run), 2 if the game/build/load did not come up, 3 – a test stalled (no log line for 90 s).
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
OD="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data"
LOG="$OD/ShadowSovereign_log.txt"
SAVES="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/PlayerProfiles/SMTest/Savegames/Story"
[ -n "$BUILD" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3; node tools/build.js > logs/last_build.txt 2>&1 || { tail -20 logs/last_build.txt; exit 2; }; }
BUILD= CLOSE= sh tools/gamestart.sh | tail -1
BUILD= CLOSE= sh tools/merchantshots.sh go RC_Main || exit 2
FAILED=0
# The F5 quick save becomes the profile's latest save (the next run would load into the fight). Moving it out of the
# profile does not help: Steam Cloud brings moved saves back on the next start (2026-10-23). At the end the save is made
# clean again and quick saved (tools/cleansave.sh, no backup): the clean one stays the latest.
MARK=$(mktemp); sleep 1
resave() { rm -f "$MARK"; tasklist | grep -qi EoCApp && { BUILD= CLOSE= NOBACKUP=1 sh tools/cleansave.sh | tail -1; }; }
trap 'resave; [ -n "$CLOSE" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null; }' EXIT
# A stalled test (intest.sh exit 3: no log line for STALL_SECS) ends the whole run: the frame and the evidence are already saved.
it() { BUILD= CLOSE= sh tools/intest.sh "$1"; r=$?; [ $r -eq 3 ] && exit 3; [ $r -ne 0 ] && FAILED=1; return 0; }
for T in nest_egg_script act2_nest act2_crown; do
  it $T
done
it act2_reload_a
# Quick save: F5 (VK 0x74); the save is written when a new .lsv appears in the profile's Story folder.
sh tools/drivet.sh focus "key 0x74"
i=0; until [ -n "$(find "$SAVES" -name '*.lsv' -newer "$MARK" 2>/dev/null | head -1)" ]; do
  i=$((i + 1)); [ $i -gt 60 ] && { echo "QUICK SAVE DID NOT HAPPEN"; exit 2; }
  tasklist | grep -qi EoCApp || { sh tools/savecrash.sh; echo "GAME EXITED"; exit 2; }
  sleep 1
done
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
it act2_reload_b
[ $FAILED -eq 0 ] && echo "ACT2 ALL PASSED" || echo "ACT2 SOME TESTS FAILED"
exit $FAILED
