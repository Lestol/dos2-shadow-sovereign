#!/bin/sh
# Send one dev-bridge command to the running game and print the new log lines.
#   sh tools/cmd.sh "<command>" [waitSeconds]
OD="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data"
LOG="$OD/ShadowSovereign_log.txt"
n=$(wc -l < "$LOG" 2>/dev/null || echo 0)
printf '%s\n' "$1" > "$OD/ShadowSovereign_cmd.txt"
sleep "${2:-3}"
tail -n +"$((n + 1))" "$LOG"
