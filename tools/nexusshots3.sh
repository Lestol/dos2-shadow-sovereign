#!/bin/sh
# Nexus frames, English UI, full size: an army of Voidwoken shadows using their own abilities (nx_void) and Sir Kael –
# his dialog and his crimson skills (shard_quest gives him, then nx_kael). Frames: shots/test_nxv_*.png, test_nxk_*.png.
# The game language is switched to English for the run and set back at the end; the game is closed.
# NX_TESTS – other tests, NX_PRE – what runs before them (default shard_quest; NX_PRE= for none), BUILD=1 – build first.
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
G="/c/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/Data/Localization/language.lsx"
cp "$G" backups/language.lsx.before_nexusshots
sed -i 's|<attribute id="Value" value="[A-Za-z]*" type="20" />|<attribute id="Value" value="English" type="20" />|' "$G"
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3
rm -f shots/test_nxk_*.png; [ -z "$NX_TESTS" ] && rm -f shots/test_nxv_*.png
SHOT_SCALE=1 SHOT_ZOOM=${SHOT_ZOOM:-900} TEST_TIMEOUT=1500 sh tools/intest.sh ${NX_PRE-shard_quest} ${NX_TESTS:-nx_kael nx_void} 2>&1 | grep -av "^  ok "
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 2
cp backups/language.lsx.before_nexusshots "$G"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
ls shots/test_nxv_*.png shots/test_nxk_*.png 2>/dev/null | wc -l
