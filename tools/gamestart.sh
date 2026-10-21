#!/bin/sh
# Start the game (windowed test env) and load the last save as fast as it allows: no fixed sleeps – click «Continue»
# every few seconds until the mod's log (rewritten when a save loads) says the level is in. Does nothing if the game
# already runs.   sh tools/gamestart.sh   -> prints "ready <level> in <s>s"
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
L="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt"
tasklist | grep -qi EoCApp && { echo "ready (already running)"; exit 0; }
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
START=$(date +%s)
loaded() { [ -f "$L" ] && [ "$(stat -c %Y "$L")" -ge "$START" ] && grep -a "dev bridge on, level" "$L" | grep -qv "Character_Creation"; }
# Start-Process: the game must not inherit this script's output, or a caller's pipe (gamestart.sh | tail) never closes
BIN="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin"
powershell -NoProfile -Command "Start-Process -FilePath '$(cygpath -w "$BIN")\EoCApp.exe' -WorkingDirectory '$(cygpath -w "$BIN")'" >/dev/null
# The menu shows after the intro; clicks before that are harmless. Repeat until the save is loaded.
until loaded; do
  loaded && break
  sh tools/drivet.sh focus "click 1162 340"
  for i in 1 2 3 4; do sleep 1; loaded && break; done
  [ $(( $(date +%s) - START )) -gt 240 ] && { echo "timeout: save not loaded"; exit 1; }
done
sh tools/cmd.sh "lua pcall(Osi.DialogRequestStop,Osi.CharacterGetHostCharacter()) return 'ok'" 2 >/dev/null
echo "ready $(grep -a 'dev bridge on, level' "$L" | tail -1 | sed 's/.*level //') in $(( $(date +%s) - START ))s"
