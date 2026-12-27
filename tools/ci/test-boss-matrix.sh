#!/usr/bin/env bash
# 069 full terminal boss/style matrix. Actual ordinary seeds in released five
# boss roster. Each case is isolated; optional explicit stage development mode
# never masquerades as a shipped native-selection proof.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
bosses=(great_one veiled_oracle briar_regent bengal_huntress lunar_guardian)
styles=(base mobility attack)
development="${MATRIX_DEVELOPMENT:-0}"
jobs="${MATRIX_JOBS:-1}"
[[ "$jobs" =~ ^[1-4]$ && "$development" =~ ^[01]$ ]] || exit 2
if (($#==2)); then bosses=("$1"); styles=("$2"); elif (($#!=0)); then exit 2; fi
full=0
((${#bosses[@]}==5 && ${#styles[@]}==3)) && full=1
if [[ -n "${MATRIX_LOG_DIR:-}" ]]; then
  mkdir -p "$MATRIX_LOG_DIR"
  tmp="$(cd "$MATRIX_LOG_DIR" && pwd)"
else
  tmp="$(mktemp -d)"
  trap 'rm -rf -- "$tmp"' EXIT
fi
seed_for() {
  case "$1" in
    great_one) echo 2;;
    veiled_oracle) echo 17;;
    briar_regent) echo 4;;
    bengal_huntress) echo 1;;
    lunar_guardian) echo 0;;
    *) return 2;;
  esac
}
run_case() {
  local boss="$1" style="$2" seed
  seed="$(seed_for "$boss")"
  [[ "$style" =~ ^(base|mobility|attack)$ ]] || return 2
  local base log="$tmp/$boss-$style.log" code=0
  base="$(mktemp -d "$tmp/$boss-$style.XXXXXX")"
  rm -f -- "$log" "$tmp/$boss-$style.status"
  local args=(--run-seed="$seed" --matrix-boss="$boss" --matrix-build="$style")
  if [[ "$development" == 1 ]]; then
    seed="${MATRIX_SEED:-$seed}"
    args=(--run-seed="$seed" --matrix-boss="$boss" --matrix-build="$style" --route-trial --boss="$boss")
  fi
  (
    export XDG_DATA_HOME="$base/data" XDG_CONFIG_HOME="$base/config" XDG_CACHE_HOME="$base/cache"
    export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
    mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
    touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
    echo "MATRIX_START $boss $style seed=$seed trial=$development" >&2
    "$godot" --headless --path "$root" --main-loop BossMatrixJourneyTree --fixed-fps 60 --quit-after 65000 -- "${args[@]}" >"$log" 2>&1 || code=$?
    printf '%s\n' "$code" >"$tmp/$boss-$style.status"
    rm -rf -- "$base"
    echo "MATRIX_FINISH $boss $style exit=$code" >&2
  )
}
pids=()
for boss in "${bosses[@]}"; do
  for style in "${styles[@]}"; do
    run_case "$boss" "$style" &
    pids+=("$!")
    if ((${#pids[@]}>=jobs)); then wait "${pids[0]}" || true; pids=("${pids[@]:1}"); fi
  done
done
for pid in "${pids[@]}"; do wait "$pid" || true; done
python3 - "$tmp" "$development" "$full" "$(IFS=,;echo "${bosses[*]}")" "$(IFS=,;echo "${styles[*]}")" <<'PY'
import json,pathlib,re,sys
root=pathlib.Path(sys.argv[1]); development=sys.argv[2]=="1"; full=sys.argv[3]=="1"
bosses=sys.argv[4].split(","); styles=sys.argv[5].split(",")
seeds={"great_one":2,"veiled_oracle":17,"briar_regent":4,"bengal_huntress":1,"lunar_guardian":0}
rows={}; errors=[]; total_checks=0
for boss in bosses:
 for style in styles:
  key=(boss,style); path=root/f"{boss}-{style}.log"; status=path.with_suffix(".status")
  if not path.exists() or not status.exists():errors.append((key,"missing process or status"));continue
  content=path.read_text(); matches=[json.loads(line.split(" ",1)[1]) for line in content.splitlines() if line.startswith("BOSS_MATRIX_ROW ")]
  if len(matches)==1:
   rows[key]=matches[0]
   print("BOSS_MATRIX_ROW "+json.dumps(matches[0],ensure_ascii=False,separators=(",",":")))
  else:errors.append((key,"missing/duplicate measurement"))
  total_checks+=sum(int(x) for x in re.findall(r"^checks: (\d+)",content,re.M))
  if status.read_text().strip()!="0" or f"RESULT: ALL PASS ({boss}/{style})" not in content or re.search(r"SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]",content):
   errors.append((key,"failed process or runtime/contract check"));print(content[-5500:])
for (boss,style),r in rows.items():
 try:
  assert r["expected_boss"]==r["boss_id"]==boss and r["style"]==style and r["development_trial"]==development
  assert development or r["seed"]==seeds[boss]
  assert len(r["picks"])==sum(r["owned"].values())==(0 if style=="base" else 6)
  ranks={"base":{},"mobility":{"swift_feet":3,"quick_recovery":3},"attack":{"ritual_strength":3,"frenzy":3}}[style]
  assert r["owned"]==ranks and {x:r["picks"].count(x) for x in set(r["picks"])}==ranks
  speed,cooldown,damage,hz={"base":(6.0,1000.0,12,2.2),"mobility":(7.44,700.0,12,2.2),"attack":(6.0,1000.0,17,2.992)}[style]
  assert abs(r["move_speed"]-speed)<1e-4 and abs(r["dash_cooldown"]-cooldown)<1e-4
  assert r["dagger_damage_stat"]==damage and abs(r["dagger_hz"]-hz)<1e-4
  assert r["hp_start"]==r["hp_max"]==10 and not r["invuln_start"] and r["boss_hp_start"]==r["boss_hp_max"]
  assert r["other_damage"]==0 and r["boss_damage"]==r["boss_hp_start"]-r["boss_hp_end"]
  assert r["received"]==r["hp_start"]-r["hp_end"]==sum(w["amount"] for w in r["wounds"])
  assert r["recap_boss"]==boss and r["outcome"]==r["flow"]==r["recap_outcome"] in ("VICTORY","DEFEAT")
  assert r["outcome"]=="VICTORY" and r["boss_hp_end"]==0 and r["hp_end"]>0 and r["victory_reveal"] or r["outcome"]=="DEFEAT" and r["hp_end"]==0 and r["boss_hp_end"]>0
  assert r["dagger_hits"]>0 and r["cast_starts"]>=r["cast_releases"]>0 and r["lmb_presses"]>0 and r["rmb_presses"]>0 and r["move_key_presses"]>0
  # Only stock dagger and staff are equipped. Nominal damage is from the
  # actual accepted Health signal (can exceed final HP on the last hit).
  # The remaining hits must correspond to real releases of the 16-damage
  # ritual cast, rather than counting a mere animation or input as contact.
  assert r["dagger_nominal"]==r["dagger_hits"]*damage
  assert 0<r["magic_nominal"]<=16*r["cast_releases"] and r["magic_nominal"]%16==0
  assert r["boss_hits"]==r["dagger_hits"]+r["magic_nominal"]//16
  assert r["game_s"]<=300.05 and r["max_no_contact_s"]<45.05
  total_checks+=1
 except AssertionError:errors.append(((boss,style),"matrix accounting/terminal/contact contract"))
print("BOSS MATRIX | BOSS | BUILD | SEED | OUTCOME | GAME S | HP END | DAMAGE IN | BOSS HP END | DAGGER HITS | DASHES")
for boss in bosses:
 for style in styles:
  r=rows.get((boss,style))
  if r:print("BOSS MATRIX |",boss,"|",style,"|",r["seed"],"|",r["outcome"],"|",round(r["game_s"],2),"|",r["hp_end"],"|",r["received"],"|",r["boss_hp_end"],"|",r["dagger_hits"],"|",r["dash_accepted"])
if full:
 if len(rows)!=15:errors.append(("matrix","not fifteen actual rows"))
 if not any(r["dash_accepted"]>0 for r in rows.values()):errors.append(("matrix","pilot did not demonstrate any actual legal dash"))
 else:total_checks+=1
 for boss in bosses:
  triplet=[rows.get((boss,style)) for style in styles]
  if all(triplet):
   invariant={(r["seed"],r["start"],r["boss_start_at"],r["boss_hp_start"]) for r in triplet}
   if len(invariant)!=1:errors.append((boss,"different starts across build budgets"))
   else:total_checks+=1
   if not any(r["outcome"]=="VICTORY" for r in triplet):errors.append((boss,"no demonstrated complete kill; review pilot/design"))
   else:total_checks+=1
   victories=[r for r in triplet if r["outcome"]=="VICTORY"]
   expected_phase=1 if boss in ("bengal_huntress","lunar_guardian") else 2
   if victories and not any(r["phase_end"]==expected_phase for r in victories):errors.append((boss,"no victorious full phase progression"))
   elif victories:total_checks+=1
   required={"bengal_huntress":("pounce","counter_pounce"),"lunar_guardian":("wide","narrow")}.get(boss,())
   if required and victories:
    if not any(all(r["releases"].get(kind,0)>0 for kind in required) for r in victories):errors.append((boss,"no victorious run observed both visible released variants"))
    else:total_checks+=1
for error in errors:print("[FAIL]",error)
print("checks: %d    failures: %d"%(total_checks,len(errors)))
print("RESULT: "+("ALL PASS (terminal boss matrix)" if not errors else "FAILURES PRESENT"))
raise SystemExit(1 if errors else 0)
PY
