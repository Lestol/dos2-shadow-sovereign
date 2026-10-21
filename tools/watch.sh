#!/bin/sh
# Wakes the orchestrator: runs in the background (run_in_background) while an agent tests; exits – and so notifies –
# when the test bench stalls (a test script runs but the game log is silent for 120 s, or the game is gone) or when
# no test script has run for 10 min (work done). User decision 2026-10-21: no silent idling.
L="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt"
idle=0
START=$(date +%s); MARK=$(mktemp)
while :; do
  sleep 20
  # a test stopped itself on a stall (intest.sh STALL): wake up even though no script runs any more
  S=$(find shots -maxdepth 1 -name "stall_*.png" -newer "$MARK" 2>/dev/null | head -1)
  [ -n "$S" ] && { echo "STALL caught by the test: $S"; rm -f "$MARK"; exit 0; }
  # check-in every 15 min whatever happens: look at the progress yourself
  [ $(( $(date +%s) - START )) -ge 900 ] && { echo "CHECK-IN: 15 min passed – look at the progress"; rm -f "$MARK"; exit 0; }
  busy=$(ps -ef | grep -v grep | grep -cE "sh tools/(intest|act2test|gamestart|merchantshots|regress)")
  if [ "$busy" -eq 0 ]; then idle=$((idle + 20)); [ $idle -ge 600 ] && { echo "IDLE: no test script for 10 min"; exit 0; }; continue; fi
  idle=0
  # building or loading the game: the log is silent by design
  ps -ef | grep -v grep | grep -qE "node tools/build.js|sh tools/gamestart.sh" && continue
  age=$(( $(date +%s) - $(stat -c %Y "$L" 2>/dev/null || echo 0) ))
  game=$(tasklist | grep -c EoCApp)
  # no game for a while is normal (closed at a run end, build, start ~90 s): only 150 s in a row is a stall
  if [ "$game" -eq 0 ]; then nogame=$((${nogame:-0} + 20)); else nogame=0; fi
  if [ ${nogame:-0} -ge 150 ]; then echo "STALL: test script running, no game for ${nogame}s"; ps -ef | grep -v grep | grep "sh tools" | awk '{print $NF}'; exit 0; fi
  [ "$game" -eq 0 ] && continue
  if [ $age -gt 180 ]; then echo "STALL: game log silent ${age}s"; tail -3 "$L" | cut -c1-150; exit 0; fi
done
