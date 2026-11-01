#!/bin/sh
# Start the game (windowed test env) and load the last save as fast as it allows: no fixed sleeps – click «Continue»
# every few seconds until the mod's log (rewritten when a save loads) says the level is in. Does nothing if the game
# already runs.   sh tools/gamestart.sh   -> prints "ready <level> in <s>s"
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
# Стенд один: пока идёт тест (замок work/stand.lock), второй прогон игру не запускает и не трогает.
ps1() { powershell -NoProfile -ExecutionPolicy Bypass -File "$@"; }
STAND_OWNER=$(cat /proc/$$/winpid 2>/dev/null || echo $$)
[ "$STAND_FORCE" = "1" ] && ps1 tools/stand.ps1 force >/dev/null 2>&1
if ! ps1 tools/stand.ps1 acquire -OwnerPid "$STAND_OWNER" -Note "gamestart" >/dev/null 2>&1; then
  ps1 tools/stand.ps1 status >&2
  echo "СТЕНД ЗАНЯТ: игру сейчас держит другой прогон (осознанно обойти: STAND_FORCE=1)" >&2
  exit 5
fi
trap 'ps1 tools/stand.ps1 release -OwnerPid "$STAND_OWNER" >/dev/null 2>&1' EXIT
L="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt"
# "Already running" only if the bridge answers: a game that is closing (or hung) must not pass for a live one.
if tasklist | grep -qi EoCApp; then
  i=0; while tasklist | grep -qi EoCApp; do
    sh tools/cmd.sh "lua return 'gs_alive'" 4 | grep -aq gs_alive && { echo "ready (already running)"; exit 0; }
    i=$((i + 1)); [ $i -ge 12 ] && { taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3; break; }
  done
fi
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
