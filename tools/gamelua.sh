#!/bin/sh
# Start the game windowed (test env), load the last save, run Lua commands through the dev bridge, print the results,
# close the game and restore the user's settings.   sh tools/gamelua.sh "<lua returning a string>" ["<lua>" ...]
# Each command runs with SM and h (host) predefined. Keep the game open with KEEP=1.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
S='local SM=Mods.ShadowSovereign.SM local h=Osi.CharacterGetHostCharacter()'
if ! tasklist | grep -qi EoCApp; then
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 on >/dev/null
  (cd "/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin" && ./EoCApp.exe >/dev/null 2>&1 &); sleep 50
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 1162 340" >/dev/null; sleep 50
  sh tools/cmd.sh "lua $S pcall(Osi.DialogRequestStop,h) return 'ok'" 3 >/dev/null
fi
for c in "$@"; do
  sh tools/cmd.sh "lua $S $c" ${WAIT:-4} | grep -a -v "^\[ShadowSovereign\] > " | tail -${LINES:-2}
done
if [ -z "$KEEP" ]; then
  taskkill //IM EoCApp.exe //F >/dev/null 2>&1
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
fi
