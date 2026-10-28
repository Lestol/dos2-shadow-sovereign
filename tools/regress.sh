#!/bin/sh
# Full in-game regression: every real test (no demos, Nexus shots or probes) in an order where they do not spoil each
# other (gift_flat levels the hero to 30 – last; kael_release removes Kael – after the other Kael tests; act1_lantern empties the army – after kael_release; skills/aoo_stay set up their own army). Fresh game, build first. act2_nest – separately on Reaper's Coast: sh tools/act2test.sh.
#   sh tools/regress.sh          → summary: each test's END line and every FAIL; exit 1 on a failure
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch
TESTS="listeners_once dismiss_no_xp dismiss_xp_party merchants_no_sovereign untouchable_targets native_skills void_survey skills skill_hints
weapons first_blade aoo_stay finish_engaged monk_melee shooter_ranged shooter_hill army_menu_options left_party shadow_ranks shard_quest kael_fight kael_guard kael_arms ustav_story_room ustav_manual ustav_kael_oath kael_release
act1_lantern oddo_quill korvin_wander manual_control oddo_staff no_blood shadow_power formation_spread merchant_single relics_gate relic_rest_note dismiss_clean native_fear melee_hold kill_free muster_scene foreign_cast hill_fight hill_bench army_pick ustav_menu ustav_weight ustav_thread ustav_boss ustav_texts keep_gifts keep_quiet gift_flat"
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; sleep 3
OUT="${TEMP:-/tmp}/regress.log"
BUILD=1 TEST_TIMEOUT=2400 sh tools/intest.sh $TESTS > "$OUT" 2>&1
CODE=$?
taskkill //IM EoCApp.exe //F >/dev/null 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null 2>&1
grep -a "^END \|FAIL\|TIMEOUT\|GAME EXITED\|BUILD FAILED" "$OUT"
grep -a "AI error\|act1 error\|quest error\|legacy error\|rank error" "$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt" | sort | uniq -c | head
exit $CODE
