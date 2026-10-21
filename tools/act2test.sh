#!/bin/sh
# Act 2 test at the real place (user 2026-10-21): the game up, the party on Reaper's Coast, then the nest test there.
#   sh tools/act2test.sh            BUILD=1 – build first; CLOSE=1 – close the game after
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
[ -n "$BUILD" ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3; node tools/build.js > logs/last_build.txt 2>&1 || { tail -20 logs/last_build.txt; exit 2; }; }
sh tools/gamestart.sh | tail -1
sh tools/merchantshots.sh go RC_Main || exit 2
CLOSE="$CLOSE" sh tools/intest.sh act2_nest
