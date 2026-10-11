#!/usr/bin/env bash
# Runs every regression gate and prints a compact summary.
HERE="$(cd "$(dirname "$0")" && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

echo "=== SLICE TESTS ==="
"$HERE/run_tests.sh" res://tests/slice_tests.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -30

echo
echo "=== SOAK TEST ==="
"$HERE/run_tests.sh" res://tests/soak_test.tscn 2>&1 | grep -E "node count:|\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -10

echo
echo "=== PAWSWIPE PROBE ==="
"$HERE/run_tests.sh" res://tests/probe.tscn 2>&1 | grep -E "HITBOX|state ->|cycle ran|hitbox opened|defeat is terminal" | tail -15

echo
echo "=== PAWSWIPE DIRECTION ==="
"$HERE/run_tests.sh" res://tests/paw_swipe_direction_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -24

echo
echo "=== CAMERA FRAMING ==="
"$HERE/run_tests.sh" res://tests/camera_framing_test.tscn 2>&1 | grep -E "screen x=|\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -16

echo
echo "=== COMMON CAT RIG ==="
# Godot caches GLB imports, so a freshly exported model still presents its previous
# skeleton until the asset is re-imported. Without this the rig gate reports on a stale
# file, which is worse than not running it at all.
"$GODOT" --headless --path "$HERE" --import > /dev/null 2>&1
"$HERE/run_tests.sh" res://tests/rig_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -20

echo
echo "=== COMMON CAT FULL CYCLE ==="
"$HERE/run_tests.sh" res://tests/cat_cycle_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -30

echo
echo "=== COMMON CAT MODEL REVIEW ==="
"$HERE/run_tests.sh" res://tests/model_review_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -8

echo
echo "=== GREAT ONE MODEL ==="
"$HERE/run_tests.sh" res://tests/boss_model_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -32

echo
echo "=== GREAT ONE PRESENTATION ==="
"$HERE/run_tests.sh" res://tests/boss_presentation_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -20

echo
echo "=== RITUAL PIT PRESENTATION ==="
"$HERE/run_tests.sh" res://tests/ritual_pit_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -20

echo
echo "=== VICTORY PRESENTATION ==="
"$HERE/run_tests.sh" res://tests/victory_presentation_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -40

echo
echo "=== RUN STATE / STAT BLOCK ==="
"$HERE/run_tests.sh" res://tests/run_state_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -40

echo
echo "=== DEFEAT ==="
"$HERE/run_tests.sh" res://tests/defeat_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -30

echo
echo "=== WORLD ==="
"$HERE/run_tests.sh" res://tests/world_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -30

echo
echo "=== CAT REGISTRY ==="
"$HERE/run_tests.sh" res://tests/cat_registry_test.tscn 2>&1 | grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -20

echo
echo "=== CAT SPECIES (RUN) ==="
SPECIES_LOG="$(mktemp)"
"$HERE/run_tests.sh" res://tests/cat_species_test.tscn > "$SPECIES_LOG" 2>&1
grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" "$SPECIES_LOG" | tail -30
# Every species runs on the shipped scene here, so its log is held to the main scene's bar.
echo "errors: $(grep -cE 'ERROR' "$SPECIES_LOG")"
grep -E "ERROR" "$SPECIES_LOG" | sort | uniq -c | sort -rn | head -5
rm -f "$SPECIES_LOG"

echo
echo "=== RUN FOUNDATION (seed, streams, pause) ==="
FOUNDATION_LOG="$(mktemp)"
"$HERE/run_tests.sh" res://tests/run_foundation_test.tscn > "$FOUNDATION_LOG" 2>&1
grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" "$FOUNDATION_LOG" | tail -30
echo "errors: $(grep -cE 'ERROR' "$FOUNDATION_LOG")"
rm -f "$FOUNDATION_LOG"

echo
echo "=== SHADOW CREATURE ==="
ENEMY_LOG="$(mktemp)"
"$HERE/run_tests.sh" res://tests/enemy_test.tscn > "$ENEMY_LOG" 2>&1
grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" "$ENEMY_LOG" | tail -30
echo "errors: $(grep -cE 'ERROR' "$ENEMY_LOG")"
grep -E "ERROR" "$ENEMY_LOG" | sort | uniq -c | sort -rn | head -5
rm -f "$ENEMY_LOG"

echo
echo "=== PLAYER DEATH WITH A CAT ==="
DEATH_LOG="$(mktemp)"
"$HERE/run_tests.sh" res://tests/player_death_carry_test.tscn > "$DEATH_LOG" 2>&1
grep -E "\[PASS\]|\[FAIL\]|checks:|RESULT:" "$DEATH_LOG" | tail -20
echo "errors: $(grep -cE 'ERROR' "$DEATH_LOG")"
grep -E "ERROR" "$DEATH_LOG" | sort | uniq -c | sort -rn | head -5
rm -f "$DEATH_LOG"

for SUITE in "AUTO ATTACK:auto_attack_test" "WAVE DIRECTOR:wave_director_test" "SURVIVORS LOOP (bot):survivors_loop_test" \
		"EXPERIENCE:experience_test" "UPGRADES:upgrade_test" "WEAPONS:weapons_test" "LEVEL UP:level_up_test" \
		"ENEMY VARIETY:enemy_variety_test" "TINY DEMON / CAT THREATS:tiny_demon_test"; do
	echo
	echo "=== ${SUITE%%:*} ==="
	SUITE_LOG="$(mktemp)"
	"$HERE/run_tests.sh" "res://tests/${SUITE##*:}.tscn" > "$SUITE_LOG" 2>&1
	grep -E "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" "$SUITE_LOG" | tail -40
	echo "errors: $(grep -cE 'ERROR' "$SUITE_LOG")"
	grep -E "ERROR" "$SUITE_LOG" | sort | uniq -c | sort -rn | head -5
	rm -f "$SUITE_LOG"
done

echo
echo "=== ENEMY LOAD (headless) ==="
"$HERE/run_tests.sh" res://tests/enemy_load_test.tscn 2>&1 | grep -E "LOAD|\[PASS\]|\[FAIL\]|checks:|RESULT:" | tail -12

echo
echo "=== MAIN SCENE (4000 frames) ==="
MAIN_LOG="$(mktemp)"
"$GODOT" --headless --path "$HERE" --quit-after 4000 > "$MAIN_LOG" 2>&1
# Count, never head: a truncated grep looks identical to a clean run.
echo "errors+warnings: $(grep -cE 'ERROR|WARNING|Stack underflow' "$MAIN_LOG")"
grep -E "ERROR|WARNING|Stack underflow" "$MAIN_LOG" | sort | uniq -c | sort -rn | head -5
rm -f "$MAIN_LOG"
