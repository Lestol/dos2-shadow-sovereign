#!/bin/sh
# Make the test save of profile SMTest clean and keep it as the latest save (the one «Continue» and every test script load):
# backup of the profile's saves -> the game up on Reaper's Coast -> test clean_save (Tests.lua: leftovers of old runs
# deleted, the hero out of combat 25 m west of the nest, a small ordinary army) -> quick save (F5) -> quick load (F8)
# -> test clean_check (no fight, no nest creatures). The older saves stay: moved out of the profile, Steam Cloud brings
# them back on the next start (2026-10-23); the clean one is simply the newest. act2test.sh and demofights.sh call this
# at their end (their F5 and map-change autosaves would else become the latest).
#   sh tools/cleansave.sh          BUILD=1 – build first; CLOSE=1 – close the game after; NOBACKUP=1 – no copy of the saves
# Exit code: 0 clean, 1 a check failed, 2 the game/build/save/load did not come up.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
OD="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data"
LOG="$OD/ShadowSovereign_log.txt"
SAVES="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/PlayerProfiles/SMTest/Savegames/Story"
STAMP=$(date +%Y%m%d-%H%M%S)
trap '[ -n "$CLOSE" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null; }' EXIT
[ -n "$BUILD" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3; node tools/build.js > logs/last_build.txt 2>&1 || { tail -20 logs/last_build.txt; exit 2; }; }
if [ -z "$NOBACKUP" ]; then
  mkdir -p "backups/SMTest_saves_$STAMP" && cp -a "$SAVES" "backups/SMTest_saves_$STAMP/" || { echo "BACKUP FAILED"; exit 2; }
  echo "backup: backups/SMTest_saves_$STAMP"
fi
BUILD= CLOSE= sh tools/gamestart.sh | tail -1
here() { sh tools/cmd.sh "lua return 'region '..tostring(Osi.GetRegion(Osi.CharacterGetHostCharacter()))" 3 | grep -aq "region $1"; }
here RC_Main || BUILD= CLOSE= sh tools/merchantshots.sh go RC_Main || exit 2
BUILD= CLOSE= sh tools/intest.sh clean_save || { echo "CLEAN FAILED"; exit 1; }
MARK=$(mktemp); sleep 1
# Quick save (F5): written when a new .lsv appears; then quick load (F8) – the log is rewritten on a load.
sh tools/drivet.sh focus "move 1770 150" "key 0x74"
i=0; until NEW=$(find "$SAVES" -name '*.lsv' -newer "$MARK" 2>/dev/null | head -1); [ -n "$NEW" ]; do
  i=$((i + 1)); [ $i -gt 60 ] && { echo "QUICK SAVE DID NOT HAPPEN"; exit 2; }
  sleep 1
done
sleep 3  # the .lsv grows for a moment after it appears
echo "saved: $NEW"
: > "$LOG"
sh tools/drivet.sh focus "key 0x77"
i=0; until grep -aq "dev bridge on" "$LOG" 2>/dev/null; do
  i=$((i + 1)); [ $i -gt 90 ] && { echo "QUICK LOAD DID NOT COME UP"; exit 2; }
  tasklist | grep -qi EoCApp || { sh tools/savecrash.sh; echo "GAME EXITED"; exit 2; }
  [ $((i % 10)) -eq 0 ] && sh tools/drivet.sh focus "key 0x77"
  sleep 2
done
BUILD= CLOSE= sh tools/intest.sh clean_check; R=$?
grep -a "error" "$LOG" | grep -av "TEST " | head -5
rm -f "$MARK"
[ $R -eq 0 ] && echo "SAVE CLEAN" || echo "SAVE NOT CLEAN"
exit $R
