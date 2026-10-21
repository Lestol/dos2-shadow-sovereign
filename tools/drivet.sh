#!/bin/sh
# drive.ps1 with a time limit (it hung twice after a level load): sh tools/drivet.sh focus "click 1162 340"
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 "$@" >/dev/null 2>&1 &
P=$!; i=0
while kill -0 $P 2>/dev/null && [ $i -lt 8 ]; do sleep 1; i=$((i + 1)); done
kill -0 $P 2>/dev/null && { kill $P 2>/dev/null; taskkill //F //T //PID $P >/dev/null 2>&1; }
exit 0
