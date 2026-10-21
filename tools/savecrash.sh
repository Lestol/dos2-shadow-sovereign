#!/bin/sh
# Save evidence when the game vanished: sh tools/savecrash.sh  (call BEFORE any restart; prints the folder)
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
DOC="$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition"
OD="$DOC/Osiris Data"
BIN="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/bin"
D="logs/crash_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$D"
cp "$OD/ShadowSovereign_log.txt" "$OD/ShadowSovereign_test.txt" "$BIN/network.log" "$BIN/gold.log" "$D/" 2>/dev/null
ls -t "$DOC/Extender Logs"/* 2>/dev/null | head -5 | while IFS= read -r f; do cp "$f" "$D/"; done
for dir in "$BIN" "$LOCALAPPDATA/CrashDumps" "$DOC" "$DOC/Extender Logs" "$DOC/Temp"; do
  find "$dir" -maxdepth 2 -name '*.dmp' -mmin -30 -exec cp {} "$D/" \; 2>/dev/null
done
echo "CRASH EVIDENCE: $D"
