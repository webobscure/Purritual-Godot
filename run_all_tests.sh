#!/usr/bin/env bash
# Runs every regression gate and prints a compact summary.
#
# Every suite runs through run_tests.sh, which starts its scene with --scene and never
# touches project.godot, so two regressions may run at once (Stage D0). Logs are private
# temporary files. The one step that writes into the project, the asset re-import, holds a
# lock so two runs never import at the same time.
#
# ONLY=<regex> runs just the suites whose scene name matches (MAIN SCENE counts as "main"),
# e.g. ONLY='enemy|main' ./run_all_tests.sh — for working on a few suites at a time.
#
# A suite fails when its scene exits non-zero, prints a FAIL, never prints its closing line
# (a hang that ran out its frame budget), or — where marked — logs an ERROR. The last line
# is the verdict; the exit code is 0 only when every suite passed.
HERE="$(cd "$(dirname "$0")" && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
# The game's main scene. The MAIN SCENE step fails if project.godot says otherwise — it
# never corrects the file.
EXPECTED_MAIN_SCENE="res://scenes/ui/title_menu.tscn"

FAILED=()
SUITES=0
CHECKS=0

# suite <title> <scene name> <lines to show (egrep)> <tail> <count errors: yes|no> [done marker]
suite() {
	local title="$1" scene="$2" show="$3" keep="$4" errors="$5" marker="${6:-checks:}"
	local log code n_err why=""
	if [ -n "${ONLY:-}" ] && ! [[ "$scene" =~ $ONLY ]]; then
		return
	fi
	SUITES=$((SUITES + 1))
	echo
	echo "=== $title ==="
	log="$(mktemp)"
	"$HERE/run_tests.sh" "res://tests/$scene.tscn" > "$log" 2>&1
	code=$?
	grep -E "$show" "$log" | tail -"$keep"
	n_err=$(grep -cE "SCRIPT ERROR|ERROR" "$log")
	if [ "$errors" = "yes" ]; then
		echo "errors: $n_err"
		grep -E "ERROR" "$log" | sort | uniq -c | sort -rn | head -5
	fi
	CHECKS=$((CHECKS + $(grep -E "^checks:" "$log" | awk '{s+=$2} END {print s+0}')))
	[ "$code" -ne 0 ] && why="$why exit $code;"
	grep -q "\[FAIL\]" "$log" && why="$why FAIL lines;"
	grep -qE "$marker" "$log" || why="$why never finished ('$marker' missing);"
	grep -q "SCRIPT ERROR" "$log" && why="$why SCRIPT ERROR;"
	[ "$errors" = "yes" ] && [ "$n_err" -gt 0 ] && why="$why $n_err errors;"
	if [[ "$scene" =~ ^spectral_leash(_upgrade)?_test$ || "$scene" == "ritual_harmony_test" ]] && grep -q "WARNING:" "$log"; then
		why="$why engine warnings;"
		grep "WARNING:" "$log"
	fi
	if [ -n "$why" ]; then
		echo "SUITE FAILED:$why"
		FAILED+=("$title")
	fi
	rm -f "$log"
}

suite "SLICE TESTS" slice_tests "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 no
suite "SOAK TEST" soak_test "node count:|\[PASS\]|\[FAIL\]|checks:|RESULT:" 10 no
suite "PAWSWIPE PROBE" probe "HITBOX|state ->|cycle ran|hitbox opened|defeat is terminal" 15 no "PawSwipe cycle ran: +true"
suite "TITLE FILM: ASH ROAD" intro_cinematic_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
suite "PAWSWIPE DIRECTION" paw_swipe_direction_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 24 no
suite "BOSS PAW TELL" boss_tell_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 100 yes
suite "MONSTER SHELL" monster_shell_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
suite "ARMOR BREAK" armor_break_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
suite "RELIC EFFECTS" relic_effects_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
suite "BOSS ROSTER TRIAL" boss_roster_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 120 yes
suite "BOSS TERRAIN PREDICTION SEEDS" boss_terrain_prediction_seed_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 180 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "boss_terrain_prediction_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	OMENS_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-boss-terrain-predictions.sh" >"$OMENS_LOG" 2>&1; then
		FAILED+=("BOSS TERRAIN PREDICTION FROM F5")
		tail -50 "$OMENS_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$OMENS_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$OMENS_LOG")))
	rm -f "$OMENS_LOG"
fi
suite "FELINE FOOTFALLS" feline_ground_stride_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "BRIAR REGENT" briar_regent_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "lunar_guardian_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	LUNAR_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-lunar-guardian.sh" >"$LUNAR_LOG" 2>&1; then
		FAILED+=("LUNAR GUARDIAN FROM F5")
		tail -50 "$LUNAR_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$LUNAR_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$LUNAR_LOG")))
	rm -f "$LUNAR_LOG"
fi
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "lunar_rhythm_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	RHYTHM_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-lunar-rhythm.sh" >"$RHYTHM_LOG" 2>&1; then
		FAILED+=("LUNAR RHYTHM FROM F5")
		tail -50 "$RHYTHM_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$RHYTHM_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$RHYTHM_LOG")))
	rm -f "$RHYTHM_LOG"
fi
suite "LUNAR RELEASE ROSTER (068)" lunar_roster_release_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "lunar_release_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	LUNAR_RELEASE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-lunar-release.sh" >"$LUNAR_RELEASE_LOG" 2>&1; then
		FAILED+=("LUNAR RELEASE FROM F5")
		tail -50 "$LUNAR_RELEASE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$LUNAR_RELEASE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$LUNAR_RELEASE_LOG")))
	rm -f "$LUNAR_RELEASE_LOG"
fi
suite "CAMERA FRAMING" camera_framing_test "screen x=|\[PASS\]|\[FAIL\]|checks:|RESULT:" 16 no

NEEDS_IMPORT=""
for s in rig_test c2_cat_test cat_cycle_test model_review_test cat_species_test player_view_test; do
	[[ "$s" =~ ${ONLY:-.} ]] && NEEDS_IMPORT=1
done
if [ -n "$NEEDS_IMPORT" ]; then
echo
echo "=== (re-import) ==="
# Godot caches GLB imports, so a freshly exported model still presents its previous
# skeleton until the asset is re-imported. Without this the rig gate reports on a stale
# file, which is worse than not running it at all. Two imports at once would write the
# same .godot/imported files, so the import holds a lock (lockf on macOS, flock on Linux).
LOCK="$HERE/.godot/purritual-import.lock"
mkdir -p "$HERE/.godot"
if command -v flock > /dev/null; then
	flock "$LOCK" "$GODOT" --headless --path "$HERE" --import > /dev/null 2>&1
elif command -v lockf > /dev/null; then
	lockf -k "$LOCK" "$GODOT" --headless --path "$HERE" --import > /dev/null 2>&1
else
	echo "no lock tool (flock/lockf): importing without a lock"
	"$GODOT" --headless --path "$HERE" --import > /dev/null 2>&1
fi
echo "done"
fi
suite "COMMON CAT RIG (rollback model)" rig_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 20 no
suite "C2 CAT MODEL / SPECIES" c2_cat_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 50 yes
# Reversible ordinary feline art pilot: actual imported shape, matched poses,
# genuine E capture/cradle/throw, and source binary/rig integrity.
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "feline_art_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FELINE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-feline-art.sh" >"$FELINE_LOG" 2>&1; then
		FAILED+=("FELINE ART FROM F5")
		tail -50 "$FELINE_LOG"
	fi
	grep -E '^checks:|^RESULT:|^FELINE CAMERA' "$FELINE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s +0 }' "$FELINE_LOG")))
	rm -f "$FELINE_LOG"
fi

suite "CAT FULL CYCLE" cat_cycle_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 no
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "cat_temperament_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" CatTemperamentJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("cat_temperament FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "COMMON CAT MODEL REVIEW" model_review_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 8 no
suite "GREAT ONE MODEL" boss_model_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 32 no
suite "NATURAL BOSS BREED MESH LIBRARY" boss_breed_library_test "\[PASS\]|\[FAIL\]|BREED_|BOSS_BREED_LIBRARY|checks:|RESULT:" 40 yes
suite "BRIAR REGENT MODEL" briar_regent_model_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 24 no
suite "BENGAL HUNTRESS MODEL (061)" bengal_huntress_model_test "BENGAL_PROJECT|BENGAL_POSE_SCREEN|\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "LUNAR GUARDIAN MODEL (065)" lunar_guardian_model_test "\[PASS\]|\[FAIL\]|checks:|RESULT:|BREED_BOUNDS|VISIBLE_JADE" 150 yes
suite "GREAT ONE PRESENTATION" boss_presentation_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 20 no
suite "GREAT ONE PHASES / HIT (D10-T)" boss_phase_hit_test "\[PASS\]|\[FAIL\]|\[KNOWN\]|checks:|RESULT:" 60 yes
suite "RITUAL PIT PRESENTATION" ritual_pit_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 20 no
suite "VICTORY PRESENTATION" victory_presentation_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 no
suite "RUN STATE / STAT BLOCK" run_state_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 no
suite "DEFEAT" defeat_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 no
suite "RUN RECAP" run_recap_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "LAST WOUND" last_wound_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "RUN REPORT" run_report_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "WORLD" world_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 no
suite "STATIC DECOR BATCHES (087)" static_decor_batch_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "static_decor_batch_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	BATCH_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-static-decor-batches.sh" >"$BATCH_LOG" 2>&1; then
		FAILED+=("STATIC DECOR BATCHES FROM F5")
		tail -55 "$BATCH_LOG"
	fi
	grep -E '^checks:|^RESULT:|^BATCH F5' "$BATCH_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$BATCH_LOG")))
	rm -f "$BATCH_LOG"
fi
suite "FORKED OMENS (D16-A TRIAL)" ritual_routes_trial_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "FOREST WINDFALL (023)" forest_windfall_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "forest_windfall_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" >"$FORK_LOG" 2>&1; then
		FAILED+=("forest_windfall FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "grand_pilgrimage_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" GrandPilgrimageJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("grand_pilgrimage FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "SWAMP CROSSING (024)" swamp_crossing_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "swamp_crossing_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" SwampCrossingJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("swamp_crossing FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "GRAVEYARD WATCH (025)" graveyard_watch_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "graveyard_watch_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" GraveyardWatchJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("graveyard_watch FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "RUINS RETURN GATE (026)" ruins_gate_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "ruins_gate_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" RuinsGateJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("ruins_gate FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

suite "ROUTE FEATURES (027)" route_features_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "route_features_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" RouteFeaturesJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("route_features FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "second_fork_comparison_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" SecondForkComparisonJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("second_fork_comparison FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

suite "QUIET BRANCH (028)" quiet_branch_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "quiet_branch_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-quiet-branch.sh" >"$FORK_LOG" 2>&1; then
		FAILED+=("quiet_branch FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

suite "CAT REFUGE PLAN (056)" cat_refuge_plan_test "\[PASS\]|\[FAIL\]|SITE |SITE SKIPPED|checks:|RESULT:" 100 yes
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "cat_refuge_journey" =~ $ONLY ]]; then
	echo
	echo "=== NATURAL CAT REFUGE FROM F5 (056) ==="
	SUITES=$((SUITES + 1))
	REFUGE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-cat-refuge.sh" >"$REFUGE_LOG" 2>&1; then
		FAILED+=("CAT REFUGE FROM F5")
		tail -50 "$REFUGE_LOG"
	fi
	grep -E '^checks:|^RESULT:|^REFUGE_SUMMARY|^REFUGE MOVEMENT' "$REFUGE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$REFUGE_LOG")))
	rm -f "$REFUGE_LOG"
fi

suite "ROUTE CONNECTIVITY (030)" connectivity_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "connectivity_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-connectivity.sh" >"$FORK_LOG" 2>&1; then
		FAILED+=("connectivity FROM F5")
		tail -45 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "forest_rootsnarer_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-forest-rootsnarer.sh" >"$FORK_LOG" 2>&1; then
		FAILED+=("forest_rootsnarer FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "native_specialist_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-native-specialists.sh" >"$FORK_LOG" 2>&1; then
		FAILED+=("native specialist FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "upgrade_guidance_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" UpgradeGuidanceJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("upgrade guidance FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "cat_folio_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" CatFolioJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("cat facts FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "bellringer_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" BellringerJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("bellringer FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi

suite "DISTRICT ACTOR WEIGHT AND SUPPORT" district_actor_motion_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 24 yes
suite "MARSH LANTERN (032)" marsh_lantern_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "marsh_lantern_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" MarshLanternJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("marsh_lantern FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "PASSAGE PRESSURE GEOMETRY (038)" passage_pressure_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "passage_pressure_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" PassagePressureJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("passage_pressure FROM F5")
		tail -40 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "district_pressure_routes_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-district-pressure-routes.sh" >"$FORK_LOG" 2>&1; then
		FAILED+=("district pressure routes FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "SECOND FORK (D23)" second_fork_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "EXPANDED PILGRIMAGE (D20-A)" expanded_world_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 150 yes
suite "CAT REGISTRY" cat_registry_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 20 no
suite "CAT RARITY BALANCE (060)" cat_rarity_balance_test "\[PASS\]|\[FAIL\]|BALANCE MATRIX|checks:|RESULT:" 50 yes
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "normal_ritual_journey" =~ $ONLY ]]; then
	echo
	echo "=== NORMAL-ONLY RITUAL FROM F5 (060) ==="
	SUITES=$((SUITES + 1))
	NORMAL_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-normal-ritual.sh" >"$NORMAL_LOG" 2>&1; then
		FAILED+=("NORMAL-ONLY RITUAL FROM F5")
		tail -55 "$NORMAL_LOG"
	fi
	grep -E '^checks:|^RESULT:|^NORMAL BALANCE seed=|^NORMAL BALANCE OFFER' "$NORMAL_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$NORMAL_LOG")))
	rm -f "$NORMAL_LOG"
fi
# These run on the shipped scene, so their logs are held to the main scene's bar.
suite "CAT SPECIES (RUN)" cat_species_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 yes
suite "ORANGE BURST (051)" orange_burst_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "mushroom_cat_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-mushroom-cat.sh" >"$FORK_LOG" 2>&1; then
		FAILED+=("mushroom cat FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "PRACTICE CLEARING" training_clearing_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 65 yes
suite "REPLAY CLEARING" replay_clearing_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "RUN FOUNDATION (seed, streams, pause)" run_foundation_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 yes
suite "SHADOW CREATURE" enemy_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 yes
# Independent mixed staged-enemy journey, with all four in a live main scene.
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "staged_enemy_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	STAGED_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-staged-enemies.sh" >"$STAGED_LOG" 2>&1; then
		FAILED+=("STAGED ENEMIES MIXED FROM F5")
		tail -55 "$STAGED_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$STAGED_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$STAGED_LOG")))
	rm -f "$STAGED_LOG"
fi

suite "ENEMY ATTACK TELLS" enemy_attack_tell_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
suite "PLAYER DEATH WITH A CAT" player_death_carry_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 20 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "living_cradle_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" LivingCradleJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("living_cradle FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "offering_history_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" OfferingHistoryJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("offering_history FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "PLAYER VIEW / RIGGED CULTIST (D12-B3)" player_view_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 50 yes
suite "AUTO ATTACK" auto_attack_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "DASH FEEDBACK / HUD" dash_feedback_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
suite "DAGGER SWEEP INTEGRATION" dagger_sweep_integration_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
suite "RITUAL CAST INTEGRATION" ritual_cast_integration_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "PRACTICE EFFIGY" practice_effigy_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "GAMEPAD COMBAT" gamepad_combat_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "ENCOUNTER REHEARSAL" encounter_rehearsal_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
suite "RITUAL CAST VIEW" ritual_cast_view_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "SPELL MUZZLES" spell_muzzle_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "RITUAL GESTURE" ritual_gesture_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "RITUAL STAFF / PLAYER PROP" ritual_staff_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "field_mounts_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" FieldMountsJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("field_mounts FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "WAVE DIRECTOR" wave_director_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "NATIVE DISTRICT ENEMIES (D20-C)" district_enemy_roster_test "\[PASS\]|\[FAIL\]|DISTRICT_SAMPLE|NATIVE_LIVE|checks:|RESULT:" 80 yes
suite "SURVIVORS LOOP (bot)" survivors_loop_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "EXPERIENCE" experience_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "CAT FOLIO FACTS (055)" cat_folio_facts_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "DECK FAIRNESS (050)" deck_fairness_test "\[PASS\]|\[FAIL\]|DECK_SAMPLE|DECK_TAGS|checks:|RESULT:" 60 yes
suite "UPGRADES" upgrade_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "UPGRADE INVENTORY GLYPHS (084)" upgrade_glyph_test "GLYPH_MASK|\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "upgrade_glyph_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	GLYPH_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-upgrade-glyphs.sh" >"$GLYPH_LOG" 2>&1; then
		FAILED+=("UPGRADE GLYPHS FROM F5")
		tail -55 "$GLYPH_LOG"
	fi
	grep -E '^checks:|^RESULT:|^GLYPH F5' "$GLYPH_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$GLYPH_LOG")))
	rm -f "$GLYPH_LOG"
fi
suite "BELL OF THE VOW (043)" vow_bell_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "RUN ARMAMENTS (D17)" armaments_test "\[PASS\]|\[FAIL\]|OFFER_SAMPLE|checks:|RESULT:" 130 yes
suite "PILGRIM CENSER (042)" pilgrim_censer_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "pilgrim_censer_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" PilgrimCenserJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("pilgrim_censer FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "WEAPONS" weapons_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "LEVEL UP" level_up_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "reroll_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" RerollJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("reroll FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "PROCESSIONAL ENEMY SCULPTS AND STEPS" processional_actor_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
suite "ENEMY VARIETY" enemy_variety_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "TINY DEMON / CAT THREATS" tiny_demon_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "GAME TIME (D0)" game_time_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 40 yes
suite "RITUAL BLESSINGS (D1)" ritual_blessing_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 80 yes
suite "PATIENT PILGRIM (059)" patient_pilgrim_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "BLESSING SCREEN / MODALS (D1)" blessing_modal_test "\[PASS\]|\[FAIL\]|LOOP|checks:|RESULT:" 30 yes
suite "SPECTRAL LEASH (D2)" spectral_leash_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 160 yes
suite "SPECTRAL LEASH UPGRADES (D3)" spectral_leash_upgrade_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 200 yes
suite "RITUAL HARMONY / SPECTRAL DECOY (D4)" ritual_harmony_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 160 yes
suite "CAPTURE FEEDBACK / HUD" capture_feedback_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
suite "READABILITY (D5-A)" readability_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "COMBAT AUDIO" combat_audio_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
suite "BOSS WEAPON AUDIO" boss_weapon_audio_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 100 yes
suite "UNBINDING AUDIO" unbinding_audio_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
suite "AUDIO PRIORITY / VOICE LIMITS (D5-A)" audio_priority_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
suite "HOSTILE WARNING AUDIO (082)" hostile_warning_audio_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 55 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "hostile_warning_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES+1))
	WARN_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-hostile-warnings.sh" >"$WARN_LOG" 2>&1; then
		FAILED+=("HOSTILE WARNINGS FROM F5")
		tail -50 "$WARN_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$WARN_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$WARN_LOG")))
	rm -f "$WARN_LOG"
fi
suite "RITUAL PRESENTATION (D5-B)" ritual_presentation_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "RITUAL OFFERING RECEIPT (D15-O)" ritual_receipt_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "COMBAT FEEDBACK (D5-C)" combat_feedback_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
suite "ARMAMENT FEEDBACK (045)" armament_feedback_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "IMPACT FEEDBACK" impact_feedback_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
suite "PLAYABILITY (D7-A)" playability_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "OFFERING AIM" offering_aim_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 130 yes
suite "OFFERING FREED CAT GUARD" offering_freed_cat_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 20 yes
suite "FIRST RUN GRIMOIRE" first_run_guide_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "SAFE PROFILE FILE TRANSACTIONS" safe_profile_file_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "settings_recovery_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	PROFILE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-settings-recovery.sh" >"$PROFILE_LOG" 2>&1; then
		FAILED+=("SETTINGS PROFILE MIGRATION / RECOVERY FROM F5")
		tail -50 "$PROFILE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$PROFILE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$PROFILE_LOG")))
	rm -f "$PROFILE_LOG"
fi

# 089. Independent low-machine graphics preferences: native pause controls,
# actual workload property counts, exact restart/profile and real boss warning.
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "graphics_quality_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES+1))
	GRAPHICS_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-graphics-quality.sh" >"$GRAPHICS_LOG" 2>&1; then
		FAILED+=("GRAPHICS QUALITY FROM F5 (089)")
		tail -65 "$GRAPHICS_LOG"
	fi
	grep -E '^checks:|^RESULT:|^GRAPHICS ' "$GRAPHICS_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$GRAPHICS_LOG")))
	rm -f "$GRAPHICS_LOG"
fi
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "history_recovery_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	RECOVERY_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-history-recovery.sh" >"$RECOVERY_LOG" 2>&1; then
		FAILED+=("REAL TERMINAL HISTORY RECOVERY FROM F5")
		tail -50 "$RECOVERY_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$RECOVERY_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$RECOVERY_LOG")))
	rm -f "$RECOVERY_LOG"
fi
suite "ENGLISH / РУССКИЙ" localization_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "unbinding_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FINAL_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-unbinding.sh" >"$FINAL_LOG" 2>&1; then
		FAILED+=("BREED EPILOGUES FROM F5")
		tail -45 "$FINAL_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FINAL_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$FINAL_LOG")))
	rm -f "$FINAL_LOG"
fi
suite "RUN HISTORY PROFILE (073)" run_history_profile_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
suite "RUN HISTORY LAYOUT (073)" run_history_layout_test "HISTORY_LAYOUT|\[PASS\]|\[FAIL\]|checks:|RESULT:" 30 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "run_history_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	HISTORY_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-run-history.sh" >"$HISTORY_LOG" 2>&1; then
		FAILED+=("RUN HISTORY FROM F5")
		tail -50 "$HISTORY_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$HISTORY_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$HISTORY_LOG")))
	rm -f "$HISTORY_LOG"
fi
suite "ACHIEVEMENT OFFLINE OUTBOX (078)" achievement_delivery_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "achievement_delivery_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	ACHIEVEMENT_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-achievement-delivery.sh" >"$ACHIEVEMENT_LOG" 2>&1; then
		FAILED+=("ACHIEVEMENT DELIVERY FROM F5")
		tail -50 "$ACHIEVEMENT_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$ACHIEVEMENT_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$ACHIEVEMENT_LOG")))
	rm -f "$ACHIEVEMENT_LOG"
fi
suite "ACHIEVEMENTS V2 (077)" achievement_v2_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 45 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "achievement_v2_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	V2_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-achievement-v2.sh" >"$V2_LOG" 2>&1; then
		FAILED+=("ACHIEVEMENTS V2 FROM F5")
		tail -55 "$V2_LOG"
	fi
	grep -E '^checks:|^RESULT:|^V2 F5' "$V2_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$V2_LOG")))
	rm -f "$V2_LOG"
fi
suite "THREAT LAYERS (085)" threat_layers_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "threat_layers_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	LAYER_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-threat-layers.sh" >"$LAYER_LOG" 2>&1; then
		FAILED+=("THREAT LAYERS FROM F5")
		tail -55 "$LAYER_LOG"
	fi
	grep -E '^checks:|^RESULT:|^LAYER F5' "$LAYER_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$LAYER_LOG")))
	rm -f "$LAYER_LOG"
fi
suite "FIELD BESTIARY" field_bestiary_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "ARCHIVE ROTATION PROTECTION (080)" profile_archive_protection_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "PERSONAL TRIALS PROFILE (075)" optional_challenges_profile_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "optional_challenges_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	TRIALS_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-personal-trials.sh" >"$TRIALS_LOG" 2>&1; then
		FAILED+=("PERSONAL TRIALS FROM F5")
		tail -50 "$TRIALS_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$TRIALS_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$TRIALS_LOG")))
	rm -f "$TRIALS_LOG"
fi
suite "GRIMOIRE COVER PROFILE (076)" grimoire_cover_profile_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "grimoire_cover_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	COVER_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-grimoire-cover.sh" >"$COVER_LOG" 2>&1; then
		FAILED+=("GRIMOIRE COVER FROM F5")
		tail -50 "$COVER_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$COVER_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$COVER_LOG")))
	rm -f "$COVER_LOG"
fi
suite "BOSS MOVEMENT DIAGRAMS (072)" boss_movement_diagram_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "boss_diagrams_journey" =~ $ONLY ]]; then
	echo
	echo "=== BOSS DIAGRAMS FROM F5 (072) ==="
	SUITES=$((SUITES + 1))
	DIAGRAM_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-boss-diagrams.sh" >"$DIAGRAM_LOG" 2>&1; then
		FAILED+=("BOSS DIAGRAMS FROM F5")
		tail -55 "$DIAGRAM_LOG"
	fi
	grep -E '^checks:|^RESULT:|^BOSS DIAGRAM F5' "$DIAGRAM_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$DIAGRAM_LOG")))
	rm -f "$DIAGRAM_LOG"
fi
suite "BESTIARY READING STATE (071)" bestiary_reading_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "bestiary_reading_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	READING_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" BestiaryReadingJourneyTree >"$READING_LOG" 2>&1; then
		FAILED+=("BESTIARY READING FROM F5")
		tail -50 "$READING_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$READING_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$READING_LOG")))
	rm -f "$READING_LOG"
fi
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "native_bestiary_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	FORK_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" NativeBestiaryJourneyTree >"$FORK_LOG" 2>&1; then
		FAILED+=("native_bestiary FROM F5")
		tail -50 "$FORK_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$FORK_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FORK_LOG")))
	rm -f "$FORK_LOG"
fi
suite "RITUAL CARDS (D11-UI)" ritual_cards_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "HUD AND CHOICE POINTER (D14-A)" hud_d14_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
suite "ASH KATANA LOOT STREAM" ash_katana_rng_test "\[PASS\]|\[FAIL\]|checks:|RESULT:|KATANA_RATES" 60 yes
if [[ "$(uname -s)" == Linux && ( -z "${ONLY:-}" || "ash_katana_journey" =~ $ONLY ) ]]; then
	SUITES=$((SUITES + 1))
	KATANA_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-ash-katana.sh" >"$KATANA_LOG" 2>&1; then
		FAILED+=("ASH KATANA FROM F5")
		tail -45 "$KATANA_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$KATANA_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$KATANA_LOG")))
	rm -f "$KATANA_LOG"
fi
suite "CURRENT RUN EQUIPMENT" run_loadout_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 80 yes
suite "HUD READABLE HIERARCHY" hud_redesign_test "\[PASS\]|\[FAIL\]|LAYOUT|checks:|RESULT:" 30 yes
suite "FERAL ANIMATION PROTOTYPE (D13-B)" feral_animation_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 60 yes
suite "FERAL READABILITY POLISH (D13-B2)" feral_readability_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
suite "FERAL FOCUSED HIT (D13-B2)" feral_hit_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
suite "FERAL RUN RECOVERY (D13-B2)" feral_run_recovery_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 110 yes
suite "FERAL UPPER HIT IMPULSE (D13-B2)" feral_hit_impulse_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 170 yes
suite "FERAL COMBAT DEV (D13-C)" feral_combat_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 70 yes
suite "SHADOW CREATURE AS FERAL (D13-C5)" feral_enemy_test "\[PASS\]|\[FAIL\]|STALE_SUPPORT|checks:|RESULT:" 40 yes
suite "ENEMY LOAD (headless)" enemy_load_test "LOAD|\[PASS\]|\[FAIL\]|checks:|RESULT:" 12 no

# Persistent large text and measured live UI geometry in both languages.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "large_text_journey" =~ $ONLY ]]; then
	echo
	echo "=== LARGE_TEXT SETTINGS FROM F5 ==="
	SUITES=$((SUITES + 1))
	LARGE_TEXT_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-large-text.sh" >"$LARGE_TEXT_LOG" 2>&1; then
		FAILED+=("LARGE_TEXT SETTINGS FROM F5")
		tail -40 "$LARGE_TEXT_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$LARGE_TEXT_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$LARGE_TEXT_LOG")))
	rm -f "$LARGE_TEXT_LOG"
fi

# Cross-process real mixer settings, group routing and silent warning parity.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "audio_mix_journey" =~ $ONLY ]]; then
	echo
	echo "=== AUDIO MIX SETTINGS FROM F5 ==="
	SUITES=$((SUITES + 1))
	MIX_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-audio-mix.sh" >"$MIX_LOG" 2>&1; then
		FAILED+=("AUDIO MIX SETTINGS FROM F5")
		tail -40 "$MIX_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$MIX_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$MIX_LOG")))
	rm -f "$MIX_LOG"
fi

# Original authored score, real master PCM/mute, loop decode and transitions.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "ritual_score" =~ $ONLY ]]; then
	echo
	echo "=== RITUAL SCORE ==="
	SUITES=$((SUITES + 1))
	SCORE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-ritual-score.sh" >"$SCORE_LOG" 2>&1; then
		FAILED+=("RITUAL SCORE")
		tail -40 "$SCORE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$SCORE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$SCORE_LOG")))
	rm -f "$SCORE_LOG"
fi

# Persistent large cursor uses native hotspots and unchanged real input coordinates.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "cursor_journey" =~ $ONLY ]]; then
	echo
	echo "=== CURSOR SETTINGS FROM F5 ==="
	SUITES=$((SUITES + 1))
	CURSOR_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-cursor.sh" >"$CURSOR_LOG" 2>&1; then
		FAILED+=("CURSOR SETTINGS FROM F5")
		tail -40 "$CURSOR_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$CURSOR_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$CURSOR_LOG")))
	rm -f "$CURSOR_LOG"
fi

# Cross-process visual-only accessibility setting and real boss window parity.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "motion_journey" =~ $ONLY ]]; then
	echo
	echo "=== MOTION SETTINGS FROM F5 ==="
	SUITES=$((SUITES + 1))
	MOTION_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-motion.sh" >"$MOTION_LOG" 2>&1; then
		FAILED+=("MOTION SETTINGS FROM F5")
		tail -40 "$MOTION_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$MOTION_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$MOTION_LOG")))
	rm -f "$MOTION_LOG"
fi

# Physical keyboard/mouse capture, cross-process persistence and malformed profiles.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "key_bindings_journey" =~ $ONLY ]]; then
	echo
	echo "=== KEY BINDINGS FROM F5 ==="
	SUITES=$((SUITES + 1))
	KEY_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-key-bindings.sh" >"$KEY_LOG" 2>&1; then
		FAILED+=("KEY BINDINGS FROM F5")
		tail -40 "$KEY_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$KEY_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$KEY_LOG")))
	rm -f "$KEY_LOG"
fi

# Unlike a suite scene, this gate boots the default main twice. The runner isolates
# the actual guide settings in separate Linux/XDG profiles; never run it on a real save.
for journey in newcomer_journey input_hints_journey gamepad_menu_journey wayfinding_shapes_journey pilgrim_map_journey enemy_intent_journey; do
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "$journey" =~ $ONLY ]]; then
	args=()
	[[ "$journey" != enemy_intent_journey ]] || args+=(--enemy-intent)
	[[ "$journey" != input_hints_journey ]] || args+=(--input-hints)
	[[ "$journey" != gamepad_menu_journey ]] || args+=(--gamepad-menu)
	[[ "$journey" != wayfinding_shapes_journey ]] || args+=(--wayfinding-shapes)
	[[ "$journey" != pilgrim_map_journey ]] || args+=(--pilgrim-map)
	echo
	echo "=== $journey FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	JOURNEY_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" "${args[@]}" >"$JOURNEY_LOG" 2>&1; then
		FAILED+=("$journey FROM F5")
		tail -40 "$JOURNEY_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$JOURNEY_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$JOURNEY_LOG")))
	rm -f "$JOURNEY_LOG"
fi
done

# The waypoint gate boots F5 with native keyboard/mouse/pad events and disposable profiles.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "pilgrim_waypoint_journey" =~ $ONLY ]]; then
	echo
	echo "=== PILGRIM WAYPOINT FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	WAYPOINT_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" --pilgrim-waypoint >"$WAYPOINT_LOG" 2>&1; then
		FAILED+=("PILGRIM WAYPOINT FROM F5")
		tail -40 "$WAYPOINT_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$WAYPOINT_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$WAYPOINT_LOG")))
	rm -f "$WAYPOINT_LOG"
fi

# D34: staged sentinel through the ordinary F5 scene and native input.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "ruins_sentinel_journey" =~ $ONLY ]]; then
	echo
	echo "=== RUINS SENTINEL FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	SENTINEL_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" --ruins-sentinel >"$SENTINEL_LOG" 2>&1; then
		FAILED+=("RUINS SENTINEL FROM F5")
		tail -45 "$SENTINEL_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$SENTINEL_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$SENTINEL_LOG")))
	rm -f "$SENTINEL_LOG"
fi

# 036: actual cursor rescue and real recapture/throw at 850x480, both languages.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "cat_rescue_journey" =~ $ONLY ]]; then
	echo
	echo "=== CAT RESCUE FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	RESCUE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" --cat-rescue >"$RESCUE_LOG" 2>&1; then
		FAILED+=("CAT RESCUE FROM F5")
		tail -45 "$RESCUE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$RESCUE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$RESCUE_LOG")))
	rm -f "$RESCUE_LOG"
fi

# 059: real delivery thresholds, chosen hunting blessing, no repeat for same actor.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "patient_pilgrim_journey" =~ $ONLY ]]; then
	echo
	echo "=== PATIENT PILGRIM FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	PATIENT_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" --patient-pilgrim >"$PATIENT_LOG" 2>&1; then
		FAILED+=("PATIENT PILGRIM FROM F5")
		tail -50 "$PATIENT_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$PATIENT_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s +0 }' "$PATIENT_LOG")))
	rm -f "$PATIENT_LOG"
fi

# 051: real timed Orange birth, pursuit, catch, manual offering and gift, both locales.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "orange_cat_journey" =~ $ONLY ]]; then
	echo
	echo "=== ORANGE CAT FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	ORANGE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" --orange-cat >"$ORANGE_LOG" 2>&1; then
		FAILED+=("ORANGE CAT FROM F5")
		tail -45 "$ORANGE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$ORANGE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$ORANGE_LOG")))
	rm -f "$ORANGE_LOG"
fi

# 041: Lunar Sickle, real staged choice/ritual in ordinary F5 EN + RU.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "lunar_sickle_journey" =~ $ONLY ]]; then
	echo
	echo "=== LUNAR SICKLE FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	SICKLE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" --lunar-sickle >"$SICKLE_LOG" 2>&1; then
		FAILED+=("LUNAR SICKLE FROM F5")
		tail -45 "$SICKLE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$SICKLE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$SICKLE_LOG")))
	rm -f "$SICKLE_LOG"
fi

# 046: 15 real rank choices and Health measurements in ordinary F5 EN + RU.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "armament_ranks_journey" =~ $ONLY ]]; then
	echo
	echo "=== ARMAMENT RANKS FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	RANKS_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-newcomer.sh" --armament-ranks >"$RANKS_LOG" 2>&1; then
		FAILED+=("ARMAMENT RANKS FROM F5")
		tail -45 "$RANKS_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$RANKS_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$RANKS_LOG")))
	rm -f "$RANKS_LOG"
fi

# 099: actual player-facing credits, six responsive layouts in each locale,
# selectable complete engine notices, copy and same-pause keyboard/pad return.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "credits_journey" =~ $ONLY ]]; then
	echo
	echo "=== OFFLINE CREDITS FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	CREDITS_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-credits.sh" >"$CREDITS_LOG" 2>&1; then
		FAILED+=("OFFLINE CREDITS FROM F5")
		tail -50 "$CREDITS_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$CREDITS_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$CREDITS_LOG")))
	rm -f "$CREDITS_LOG"
fi

# 049: nine equal-choice fixture runs and measured distinct style advantages.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "build_styles_journey" =~ $ONLY ]]; then
	echo
	echo "=== EQUAL CHOICE BUILD STYLES FROM F5 ==="
	SUITES=$((SUITES + 1))
	STYLES_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-build-styles.sh" >"$STYLES_LOG" 2>&1; then
		FAILED+=("build styles FROM F5")
		tail -50 "$STYLES_LOG"
	fi
	grep -E '^checks:|^RESULT:|^STYLE_COMPARE' "$STYLES_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$STYLES_LOG")))
	rm -f "$STYLES_LOG"
fi

# 050 natural XP: timed births, real kills & XP pickups, first three normal choices.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "natural_deck_journey" =~ $ONLY ]]; then
	echo
	echo "=== NATURAL XP DRAFT FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	DRAFT_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" NaturalDeckJourneyTree >"$DRAFT_LOG" 2>&1; then
		FAILED+=("natural deck FROM F5")
		tail -50 "$DRAFT_LOG"
	fi
	grep -E '^checks:|^RESULT:|^NATURAL_LEVEL|^NATURAL_DECK_SUMMARY' "$DRAFT_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$DRAFT_LOG")))
	rm -f "$DRAFT_LOG"
fi

# Accessibility journey: real keyboard and controller deliveries across two process launches.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "accessible_input_journey" =~ $ONLY ]]; then
	echo
	echo "=== ACCESSIBLE INPUT FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	ACCESS_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-accessible-input.sh" >"$ACCESS_LOG" 2>&1; then
		FAILED+=("ACCESSIBLE INPUT FROM F5")
		tail -40 "$ACCESS_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$ACCESS_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$ACCESS_LOG")))
	rm -f "$ACCESS_LOG"
fi


# 097 cross-menu actual locale/accessibility F5 audit and real player interactions.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "full_access_audit" =~ $ONLY ]]; then
	echo
	echo "=== FULL ACCESS AND LANGUAGE AUDIT FROM F5 ==="
	SUITES=$((SUITES + 1))
	FULL_ACCESS_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-full-access-audit.sh" >"$FULL_ACCESS_LOG" 2>&1; then
		FAILED+=("FULL ACCESS AND LANGUAGE AUDIT FROM F5")
		tail -50 "$FULL_ACCESS_LOG"
	fi
	grep -E '^checks:|^RESULT:|^ACCESS AUDIT ' "$FULL_ACCESS_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FULL_ACCESS_LOG")))
	rm -f "$FULL_ACCESS_LOG"
fi

if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "title_menu" =~ $ONLY ]]; then
  SUITES=$((SUITES+1))
  TITLE_LOG="$(mktemp)"
  if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-title-menu.sh" >"$TITLE_LOG" 2>&1; then
    FAILED+=("TITLE MENU AND PLAY")
    tail -60 "$TITLE_LOG"
  fi
  grep -E '^checks:|^RESULT:' "$TITLE_LOG"
  CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$TITLE_LOG")))
  rm -f "$TITLE_LOG"
fi

if [ -z "${ONLY:-}" ] || [[ "main" =~ $ONLY ]]; then
echo
echo "=== MAIN SCENE (4000 frames) ==="
# The game itself, by its expected path: project.godot must name it (a mismatch fails and
# is left for a person to fix), and the run starts that scene explicitly.
SUITES=$((SUITES + 1))
ACTUAL_MAIN_SCENE="$(sed -n 's/^run\/main_scene="\(.*\)"$/\1/p' "$HERE/project.godot")"
MAIN_WHY=""
echo "expected main scene: $EXPECTED_MAIN_SCENE"
echo "project.godot says:  $ACTUAL_MAIN_SCENE"
if [ "$ACTUAL_MAIN_SCENE" != "$EXPECTED_MAIN_SCENE" ]; then
	MAIN_WHY="$MAIN_WHY project.godot names '$ACTUAL_MAIN_SCENE';"
fi
MAIN_DIR="$(mktemp -d)"
"$GODOT" --headless --path "$HERE" --scene "$EXPECTED_MAIN_SCENE" --log-file "$MAIN_DIR/godot.log" \
	--quit-after 4000 > "$MAIN_DIR/out.log" 2>&1
MAIN_CODE=$?
# Keep original clearing smoke in addition to default title.
"$GODOT" --headless --path "$HERE" --scene res://scenes/world/ritual_clearing.tscn \
  --log-file "$MAIN_DIR/clearing.log" --quit-after 4000 >> "$MAIN_DIR/out.log" 2>&1 || MAIN_CODE=$?
# A test scene in its place would print its tally: that is a failure, not a pass.
grep -qE "^checks:|RESULT:" "$MAIN_DIR/out.log" && MAIN_WHY="$MAIN_WHY a test scene ran instead of the game;"
# Count, never head: a truncated grep looks identical to a clean run.
MAIN_ERRORS=$(grep -cE 'ERROR|WARNING|Stack underflow' "$MAIN_DIR/out.log")
echo "errors+warnings: $MAIN_ERRORS"
grep -E "ERROR|WARNING|Stack underflow" "$MAIN_DIR/out.log" | sort | uniq -c | sort -rn | head -5
[ "$MAIN_CODE" -ne 0 ] && MAIN_WHY="$MAIN_WHY exit $MAIN_CODE;"
[ "$MAIN_ERRORS" -gt 0 ] && MAIN_WHY="$MAIN_WHY $MAIN_ERRORS errors/warnings;"
grep -qE "Failed loading scene" "$MAIN_DIR/out.log" && MAIN_WHY="$MAIN_WHY scene failed to load;"
if [ -n "$MAIN_WHY" ]; then
	echo "SUITE FAILED:$MAIN_WHY"
	FAILED+=("MAIN SCENE")
fi
rm -rf "$MAIN_DIR"
fi

# 083: real accepted thresholds, measured world-space breathing, reduced mode.
suite "ALTAR BREATHING (083)" altar_breathing_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 40 yes
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "altar_breathing_journey" =~ $ONLY ]]; then
	echo
	echo "=== ALTAR BREATHING FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	BREATH_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" AltarBreathingJourneyTree >"$BREATH_LOG" 2>&1; then
		FAILED+=("ALTAR BREATHING FROM F5")
		tail -50 "$BREATH_LOG"
	fi
	grep -E '^checks:|^RESULT:|^BREATH SAMPLE|^BREATH GEOMETRY|^BREATH REDUCED' "$BREATH_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s +0 }' "$BREATH_LOG")))
	rm -f "$BREATH_LOG"
fi

# 057: actual accepted species gift responses, both locales, real F5.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "altar_gifts_journey" =~ $ONLY ]]; then
	echo
	echo "=== ALTAR GIFTS FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	GIFT_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-windfall.sh" AltarGiftsJourneyTree >"$GIFT_LOG" 2>&1; then
		FAILED+=("ALTAR GIFTS FROM F5")
		tail -45 "$GIFT_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$GIFT_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$GIFT_LOG")))
	rm -f "$GIFT_LOG"
fi

# 063: real second committed Bengal mark, accepted/rejected Health and phase.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "bengal_counterjump_journey" =~ $ONLY ]]; then
	echo
	echo "=== BENGAL COUNTERJUMP FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	COUNTER_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-bengal-counterjump.sh" >"$COUNTER_LOG" 2>&1; then
		FAILED+=("BENGAL COUNTERJUMP FROM F5")
		tail -50 "$COUNTER_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$COUNTER_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s +0 }' "$COUNTER_LOG")))
	rm -f "$COUNTER_LOG"
fi

# 064: ordinary natural Bengal summons, real route and closing offering.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "bengal_release_journey" =~ $ONLY ]]; then
	echo
	echo "=== BENGAL RELEASE FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	RELEASE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-bengal-release.sh" >"$RELEASE_LOG" 2>&1; then
		FAILED+=("BENGAL RELEASE FROM F5")
		tail -55 "$RELEASE_LOG"
	fi
	grep -E '^checks:|^RESULT:|^BENGAL RELEASE seed=' "$RELEASE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$RELEASE_LOG")))
	rm -f "$RELEASE_LOG"
fi

# 062 Bengal: explicit trial F5, physical player evasion and one landing.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "bengal_jump_journey" =~ $ONLY ]]; then
	echo
	echo "=== BENGAL JUMP TRIAL FROM F5 (EN + RU) ==="
	SUITES=$((SUITES + 1))
	BENGAL_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-bengal-jump.sh" >"$BENGAL_LOG" 2>&1; then
		FAILED+=("BENGAL JUMP TRIAL FROM F5")
		tail -45 "$BENGAL_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$BENGAL_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$BENGAL_LOG")))
	rm -f "$BENGAL_LOG"
fi

# 069 focused ordinary Lunar outer-melee pressure regression.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "lunar_chase_pressure" =~ $ONLY ]]; then
	echo
	echo "=== LUNAR OUTER MELEE PRESSURE FROM F5 ==="
	SUITES=$((SUITES + 1))
	LUNAR_PRESSURE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-lunar-chase-pressure.sh" >"$LUNAR_PRESSURE_LOG" 2>&1; then
		FAILED+=("LUNAR OUTER MELEE PRESSURE FROM F5")
		tail -45 "$LUNAR_PRESSURE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$LUNAR_PRESSURE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s + 0 }' "$LUNAR_PRESSURE_LOG")))
	rm -f "$LUNAR_PRESSURE_LOG"
fi

# 069 full terminal matrix is a deliberately longer opt-in regression.
# ONLY=boss_matrix GODOT=/path/to/godot MATRIX_JOBS=3 ./run_all_tests.sh
if [[ "$(uname -s)" == Linux ]] && [[ "${ONLY:-}" == *boss_matrix* ]]; then
	echo
	echo "=== FIVE-BOSS TERMINAL BUILD MATRIX (069) ==="
	SUITES=$((SUITES + 1))
	MATRIX_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-boss-matrix.sh" >"$MATRIX_LOG" 2>&1; then
		FAILED+=("FIVE-BOSS TERMINAL BUILD MATRIX")
		tail -45 "$MATRIX_LOG"
	fi
	grep -E '^BOSS MATRIX|^checks:|^RESULT:' "$MATRIX_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$MATRIX_LOG")))
	rm -f "$MATRIX_LOG"
fi


# 081 scene-local original district ambience, actual F5 and physical borders.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "district_ambience" =~ $ONLY ]]; then
	echo
	echo "=== DISTRICT AMBIENCE FROM F5 ==="
	SUITES=$((SUITES + 1))
	AMBIENCE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-district-ambience.sh" >"$AMBIENCE_LOG" 2>&1; then
		FAILED+=("DISTRICT AMBIENCE FROM F5")
		tail -50 "$AMBIENCE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$AMBIENCE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$AMBIENCE_LOG")))
	rm -f "$AMBIENCE_LOG"
fi


# 079 explicit local profile transfer: actual pause/settings, native picker
# signal, before/after bytes, fresh boots, OS write failure and interruption.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "profile_transfer" =~ $ONLY ]]; then
	echo
	echo "=== LOCAL PROFILE TRANSFER FROM F5 ==="
	SUITES=$((SUITES + 1))
	PROFILE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-profile-transfer.sh" >"$PROFILE_LOG" 2>&1; then
		FAILED+=("LOCAL PROFILE TRANSFER FROM F5")
		tail -55 "$PROFILE_LOG"
	fi
	grep -E '^checks:|^RESULT:' "$PROFILE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$PROFILE_LOG")))
	rm -f "$PROFILE_LOG"
fi


# 080 historical D23/V1 profiles through the current native F5 and startup
# transaction; opt-in old facts reach the local preview adapter only.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "profile_compatibility" =~ $ONLY ]]; then
	echo
	echo "=== HISTORICAL PROFILE COMPATIBILITY (080) ==="
	SUITES=$((SUITES + 1))
	COMPAT_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-profile-compatibility.sh" >"$COMPAT_LOG" 2>&1; then
		FAILED+=("HISTORICAL PROFILE COMPATIBILITY (080)")
		tail -65 "$COMPAT_LOG"
	fi
	grep -E '^checks:|^RESULT:|^COMPAT 080' "$COMPAT_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$COMPAT_LOG")))
	rm -f "$COMPAT_LOG"
fi



# 086 measured real-time startup/paused-guide verification. Opt-in because
# actual wall measurements are noisy/expensive under a busy CI runner.
if [[ "$(uname -s)" == Linux ]] && [[ "${ONLY:-}" == *startup_preparation* ]]; then
	echo
	echo "=== STARTUP PREPARATION FROM REAL-TIME F5 ==="
	SUITES=$((SUITES + 1))
	STARTUP_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-startup-preparation.sh" >"$STARTUP_LOG" 2>&1; then
		FAILED+=("STARTUP PREPARATION FROM F5")
		tail -50 "$STARTUP_LOG"
	fi
	grep -E '^PREP_RESULT|^PREP_SIGNATURE|^PREP_PAUSE|^checks:|^RESULT:' "$STARTUP_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$STARTUP_LOG")))
	rm -f "$STARTUP_LOG"
fi

# 088 retained long-fight presentation pools, actual F5 and seeded wave peaks.
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "long_fight_effects" =~ $ONLY ]]; then
	echo "=== LONG FIGHT EFFECT LIMITS FROM F5 ==="
	FX_LOG="$(mktemp)"
	if ! GODOT="$GODOT" "$HERE/tools/ci/test-long-fight-effects.sh" >"$FX_LOG" 2>&1; then
		FAILED+=("LONG FIGHT EFFECT LIMITS FROM F5")
		tail -55 "$FX_LOG"
	fi
	grep -E '^checks:|^RESULT:|^FX_SIGNATURE ' "$FX_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$FX_LOG")))
	rm -f "$FX_LOG"
fi

# 094 bounded render-cache generations and long ordinary F5 scene lifetime.
suite "RESOURCE CACHE LIFETIME (094)" resource_cache_lifetime_test "\[PASS\]|\[FAIL\]|checks:|RESULT:" 90 yes
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "distinct_map_cache_journey" =~ $ONLY ]]; then
	echo
	echo "=== DISTINCT MAP CACHE (094) ==="
	SUITES=$((SUITES+1))
	CACHE_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-distinct-map-cache.sh" >"$CACHE_LOG" 2>&1; then
		FAILED+=("DISTINCT MAP CACHE (094)")
		tail -55 "$CACHE_LOG"
	fi
	grep -E '^checks:|^RESULT:|^DISTINCT CACHE' "$CACHE_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$CACHE_LOG")))
	rm -f "$CACHE_LOG"
fi
if [[ "$(uname -s)" == Linux ]] && [[ -z "${ONLY:-}" || "long_session_journey" =~ $ONLY ]]; then
	echo
	echo "=== LONG SESSION / SCENE LIFETIME (094) ==="
	SUITES=$((SUITES+1))
	LONG_LOG="$(mktemp)"
	if ! GODOT="$GODOT" bash "$HERE/tools/ci/test-long-session.sh" >"$LONG_LOG" 2>&1; then
		FAILED+=("LONG SESSION / SCENE LIFETIME (094)")
		tail -80 "$LONG_LOG"
	fi
	grep -E '^checks:|^RESULT:|^LONG 094 (SAMPLE|DELIVERY|TERMINAL|COHORTS|SUMMARY)' "$LONG_LOG"
	CHECKS=$((CHECKS + $(awk '/^checks:/ { s += $2 } END { print s+0 }' "$LONG_LOG")))
	rm -f "$LONG_LOG"
fi

echo
echo "================================="
echo "REGRESSION: $SUITES suites, $CHECKS checks, ${#FAILED[@]} failed"
if [ ${#FAILED[@]} -gt 0 ]; then
	printf '  failed: %s\n' "${FAILED[@]}"
	echo "RESULT: FAILURES PRESENT"
	exit 1
fi
echo "RESULT: ALL PASS"
exit 0
