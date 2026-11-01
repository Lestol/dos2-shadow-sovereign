#!/bin/sh
# Run in-game tests (src/Lua/Server/Tests.lua) and print their results.
#   sh tools/intest.sh [test ...]        default: all tests; reuses a running game, otherwise starts one (test env)
#   BUILD=1  close the game, build and install the mod first (the .pak is locked while the game runs)
#   CLOSE=1  close the game and restore the user's settings afterwards (tools/testenv.ps1 off)
#   TEST_TIMEOUT=600  seconds per test
#   STALL_SECS=90     watchdog: no new line in the dev log this long while a test runs -> frame + evidence, exit 3
#   STAND_FORCE=1     take the stand lock even if another run holds it (only after a killed run left it)
# Exit code: 0 all passed, 1 a check failed or a test timed out, 2 the game or the build did not come up,
#            3 a test stalled, 5 the stand is taken by another agent (tools/stand.ps1).
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
OD="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data"
LOG="$OD/ShadowSovereign_log.txt"
RES="$OD/ShadowSovereign_test.txt"
BIN="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin"
ps1() { powershell -NoProfile -ExecutionPolicy Bypass -File "$@"; }
# Стенд (игра и тестовый профиль SMTest) один: замок work/stand.lock, чтобы два агента не запускали игру и не
# правили профиль одновременно. Снимается сам при выходе; после прерванного прогона его снимает STAND_FORCE=1.
# $$ в Git Bash – это MSYS-номер, а Windows-процессы ищутся по winpid, иначе замок сразу считался бы брошенным.
STAND_OWNER=$(cat /proc/$$/winpid 2>/dev/null || echo $$)
[ "$STAND_FORCE" = "1" ] && ps1 tools/stand.ps1 force >/dev/null 2>&1
if ! ps1 tools/stand.ps1 acquire -OwnerPid "$STAND_OWNER" -Note "intest: $*" >/dev/null 2>&1; then
  ps1 tools/stand.ps1 status >&2
  echo "СТЕНД ЗАНЯТ: второй тест не запускаем; осознанно обойти замок: STAND_FORCE=1" >&2
  exit 5
fi
trap 'ps1 tools/stand.ps1 release -OwnerPid "$STAND_OWNER" >/dev/null 2>&1' EXIT
# SHOT_ZOOM=<wheel>: pull the camera in before each shot (the game resets it when the turn passes); t:Shot(name, wheel) sets it per shot.
# ZOOM_STEP=25: the wheel in small steps (one big turn of 90+ jumped the combat camera all the way in, 25 x 5 gave a
# middle zoom, 2026-10-30); unset – one turn as before.
zoom() { WD=$(ls -d /c/Users/Daniil/.claude/plugins/cache/universal-modder/universal-modder/*/um/ps1/WinDrive.ps1 | head -1)
  WH="wheel $ZW"
  if [ -n "$ZOOM_STEP" ]; then WH=$(awk -v z="$ZW" -v s="$ZOOM_STEP" 'BEGIN { n = int((z < 0 ? -z : z) / s); d = (z < 0 ? -s : s); for (i = 0; i < n; i++) printf "wheel %d\nsleep 60\n", d }'); fi
  printf "focus
move 800 420
%s
move 1770 150
sleep 400
" "$WH" | ps1 "$WD" -Proc EoCApp >/dev/null; }
running() { tasklist | grep -qi EoCApp; }
# t:Shot frame: tools/shot.ps1 restores a minimized window; a frame it cannot write is a FAIL line after the test's lines
shoot() { SO=$(ps1 tools/shot.ps1 "shots/test_$1.png" -Scale "${SHOT_SCALE:-0.5}" 2>&1) && return 0
  SHOTFAIL="$SHOTFAIL  FAIL shot $1: $(echo "$SO" | tr -d '\r' | tail -1)
"; }
# t:Shot / t:Rec wait for this: the frame is written, the recording runs (Tests.lua Ctx:Ack)
ack() { printf '%s\n' "$1" > "$OD/ShadowSovereign_ack.txt"; }
send() { printf '%s\n' "$1" > "$OD/ShadowSovereign_cmd.txt"; }
# t:Rec(name, secs): ffmpeg records the game window's client area (on screen, window in front) to shots/rec_<name>.mp4
# in the background; tools/nexusgif.sh makes the gif. FFMPEG – path to ffmpeg.exe.
FFMPEG=${FFMPEG:-/c/Users/Daniil/ffmpeg/bin/ffmpeg.exe}
record() { RR=$(ps1 tools/gamerect.ps1 | tr -d '\r'); RX=$(echo "$RR" | cut -d' ' -f1); RY=$(echo "$RR" | cut -d' ' -f2)
  RW=$(echo "$RR" | cut -d' ' -f3); RH=$(echo "$RR" | cut -d' ' -f4)
  [ -n "$RH" ] || { SHOTFAIL="$SHOTFAIL  FAIL rec $1: no game window ($RR)
"; return; }
  rm -f "shots/rec_$1.mp4"
  "$FFMPEG" -nostdin -y -loglevel error -f gdigrab -framerate 15 -draw_mouse 0 -offset_x "$RX" -offset_y "$RY" \
    -video_size "${RW}x${RH}" -t "$2" -i desktop -c:v libx264 -preset ultrafast -crf 14 -pix_fmt yuv420p \
    "shots/rec_$1.mp4" </dev/null >"logs/rec_$1.txt" 2>&1 & }

if [ -n "$BUILD" ]; then
  taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3
  node tools/build.js > logs/last_build.txt 2>&1 || { tail -20 logs/last_build.txt; echo "BUILD FAILED"; exit 2; }
  tail -1 logs/last_build.txt
fi

if ! running; then
  [ -s "$LOG" ] && [ -n "$(find "$LOG" -mmin -30 2>/dev/null)" ] && sh tools/savecrash.sh
  ps1 tools/testenv.ps1 on >/dev/null
  : > "$LOG"
  # Start-Process: the game must not inherit this script's output, or a caller's pipe never closes.
  powershell -NoProfile -Command "Start-Process -FilePath '$(cygpath -w "$BIN")\\EoCApp.exe' -WorkingDirectory '$(cygpath -w "$BIN")'" >/dev/null
  # Main menu -> "Continue" (the last save of profile SMTest), then wait for the dev bridge instead of fixed sleeps.
  i=0; until grep -aq "dev bridge on" "$LOG" 2>/dev/null; do
    i=$((i + 1)); [ $i -gt 60 ] && { echo "GAME DID NOT LOAD (no 'dev bridge on' in 5 min)"; exit 2; }
    running || { sh tools/savecrash.sh; echo "GAME EXITED"; exit 2; }
    [ $i -ge 8 ] && [ $((i % 4)) -eq 0 ] && sh tools/drivet.sh focus "click 1162 340"
    sleep 5
  done
  send "lua local h=Osi.CharacterGetHostCharacter() pcall(Osi.DialogRequestStop,h) return 'ready'"; sleep 3
fi

if [ $# -eq 0 ]; then
  set -- $(sh tools/cmd.sh tests 3 | tail -1 | sed 's/^.*Sovereign. //')
fi
FAILED=0
for name in "$@"; do
  rm -f "$RES"
  send "test $name"
  START=$(date +%s); SHOTS=""; RECS=""; CLICKS=""; SHOTFAIL=""; LSIZE=$(stat -c %s "$LOG" 2>/dev/null || echo 0); LCHG=$START
  while :; do
    sleep 1
    if [ -f "$RES" ]; then
      for s in $(grep -a "^SHOT " "$RES" | cut -d' ' -f2); do
        case " $SHOTS " in *" $s "*) ;; *) SHOTS="$SHOTS $s"; ZW=$(grep -a "^SHOT $s " "$RES" | head -1 | cut -d' ' -f3); ZW=${ZW:-$SHOT_ZOOM}; [ -n "$ZW" ] && zoom; shoot "$s"; ack "$s" ;; esac
      done
      for r in $(grep -a "^REC " "$RES" | cut -d' ' -f2); do
        case " $RECS " in *" $r "*) ;; *) RECS="$RECS $r"; RL=$(grep -a "^REC $r " "$RES" | head -1 | tr -d '\r')
          ZW=$(echo "$RL" | cut -d' ' -f4); ZW=${ZW:-$SHOT_ZOOM}; [ -n "$ZW" ] && zoom; record "$r" "$(echo "$RL" | cut -d' ' -f3)"; sleep 0.5; ack "rec_$r" ;; esac
      done
      # t:Click: accept a message box (Lua cannot close it); "CLICK n_x_y", each line once
      for c in $(grep -a "^CLICK " "$RES" | cut -d' ' -f2 | tr -d '\r'); do
        xy=${c#*_}; case " $CLICKS " in *" $c "*) ;; *) CLICKS="$CLICKS $c"; ps1 tools/drive.ps1 focus "click ${xy%_*} ${xy#*_}" >/dev/null 2>&1 ;; esac
      done
      # t:Orbit: a slow camera turn in the background (gifs), "ROT n_dx_steps"; the cursor goes back to the minimap
      for c in $(grep -a "^ROT " "$RES" | cut -d' ' -f2 | tr -d '\r'); do
        ds=${c#*_}; case " $CLICKS " in *" r$c "*) ;; *) CLICKS="$CLICKS r$c"
          (ps1 tools/camrot.ps1 -Dx "${ds%_*}" -Steps "${ds#*_}" >/dev/null 2>&1; ps1 tools/gamerect.ps1 >/dev/null 2>&1) & ;; esac
      done
      grep -aq "^END $name " "$RES" && break
    fi
    if [ $(( $(date +%s) - START )) -gt "${TEST_TIMEOUT:-600}" ]; then echo "TIMEOUT $name"; FAILED=1; break; fi
    running || { sh tools/savecrash.sh; echo "GAME EXITED during $name"; exit 2; }
    # Watchdog: the dev log is the test's heartbeat (a log rewritten on a load counts as a change too).
    NOW=$(date +%s); SZ=$(stat -c %s "$LOG" 2>/dev/null || echo 0)
    if [ "$SZ" != "$LSIZE" ]; then LSIZE=$SZ; LCHG=$NOW
    elif [ $((NOW - LCHG)) -gt "${STALL_SECS:-90}" ]; then
      FR="shots/stall_$(date +%H%M%S).png"; ps1 tools/shot.ps1 "$FR" -Scale 0.5 >/dev/null 2>&1
      LAST=$(grep -a "TEST" "$LOG" | tail -1 | sed 's/^\[ShadowSovereign\] //')
      echo "STALL: $name, последний шаг: $LAST, кадр: $FR"
      sh tools/savecrash.sh; exit 3
    fi
  done
  [ -f "$RES" ] && { cat "$RES"; echo; grep -aq "FAIL" "$RES" && FAILED=1; }
  # a frame the test asked for and did not get (tools/shot.ps1 exit code) is a failure, not a silent pass
  [ -n "$SHOTFAIL" ] && { printf '%s' "$SHOTFAIL"; FAILED=1; }
done

if [ -n "$CLOSE" ]; then
  taskkill //IM EoCApp.exe //F >/dev/null 2>&1
  ps1 tools/testenv.ps1 off >/dev/null
fi
[ $FAILED -eq 0 ] && echo "ALL PASSED" || echo "SOME CHECKS FAILED"
exit $FAILED
