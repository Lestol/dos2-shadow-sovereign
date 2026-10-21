#!/bin/sh
# Send one dev-bridge command to the running game and print the new log lines.
#   sh tools/cmd.sh "<command>" [waitSeconds]
OD="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data"
LOG="$OD/ShadowSovereign_log.txt"
n=$(wc -l < "$LOG" 2>/dev/null || echo 0)
CF="$OD/ShadowSovereign_cmd.txt"
# the bridge empties the file when it takes a command (Debug.lua Poll): wait for that, or the previous command is overwritten
i=0; while [ -s "$CF" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
[ -s "$CF" ] && echo "cmd.sh: bridge did not take the previous command in 10 s, overwriting" >&2
printf '%s\n' "$1" > "$CF"
sleep "${2:-3}"
tail -n +"$((n + 1))" "$LOG"
