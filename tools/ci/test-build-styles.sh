#!/usr/bin/env bash
# 049 controlled comparisons; all nine processes use fresh disposable profiles.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
styles=(speed contact ritual)
tasks=(route crowd boss)
if (($#==2)); then styles=("$1"); tasks=("$2"); fi
for style in "${styles[@]}"; do
 for task in "${tasks[@]}"; do
   export XDG_DATA_HOME="$tmp/$style/$task/data" XDG_CONFIG_HOME="$tmp/$style/$task/config" XDG_CACHE_HOME="$tmp/$style/$task/cache"
   export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
   mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
   touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
   log="$tmp/$style-$task.log"
   "$godot" --headless --path "$root" --main-loop BuildStylesJourneyTree --fixed-fps 60 --quit-after 25000 -- --run-seed=42 --bench-build="$style" --bench-task="$task" 2>&1 | tee "$log"
   grep -Fqx "RESULT: ALL PASS ($style/$task)" "$log"
   ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$log" || exit 1
 done
done
# A full matrix (not an individual debugging case) must demonstrate the three
# distinct advantages using the *measured* health change and physics times.
if (($#==0)); then
  python3 - "$tmp" <<'PY'
import json,pathlib,sys
root=pathlib.Path(sys.argv[1])
styles=("speed","contact","ritual")
tasks=("route","crowd","boss")
rows={}
for style in styles:
    for task in tasks:
        lines=(root/f"{style}-{task}.log").read_text().splitlines()
        found=[json.loads(line.split(" ",1)[1]) for line in lines if line.startswith("STYLE_RESULT ")]
        assert len(found)==1,(style,task,"missing/duplicate measurement")
        r=found[0]; rows[style,task]=r
        assert r["style"]==style and r["task"]==task and r["seed"]==42, r
        assert len(r["picks"])==sum(r["owned"].values())==5, r
        assert r["hp_start"]==10 and r["hp_end"]==r["hp_start"]-r["received"],r
        assert 0<r["hp_end"]<=10 and r["game_s"]>0,r
        assert r["received"]==sum(w["amount"] for w in r["wounds"]),r
for style in styles:
    r=rows[style,"route"]
    assert r["route_layout"]==rows["speed","route"]["route_layout"] and r["energy"]==3 and r["offering_source"]=="manual_throw",r
    assert abs(r["carry_m"]-rows["speed","route"]["carry_m"])<1.5,r
    c=rows[style,"crowd"]
    assert c["positions"]==rows["speed","crowd"]["positions"] and c["initial_enemy_hp"]==180 and c["damage"]==180 and c["killed"]==6 and c["complete"],c
    b=rows[style,"boss"]
    assert b["boss_start"]==4000 and b["damage"]==b["boss_start"]-b["boss_end"] and 12<=b["game_s"]<12.05 and b["terminal_state"]=="BOSS_FIGHT",b
for t in tasks:
    print("STYLE_COMPARE",t,[(s,round(rows[s,t]["game_s"],3),rows[s,t]["hp_end"],rows[s,t].get("damage",0)) for s in styles])
assert rows["speed","route"]["game_s"]<.90*min(rows["contact","route"]["game_s"],rows["ritual","route"]["game_s"]),"speed does not reliably shave at least 10% off the same delivery"
assert rows["contact","crowd"]["game_s"]<.90*min(rows["speed","crowd"]["game_s"],rows["ritual","crowd"]["game_s"]),"contact does not clear the same six actual enemies at least 10% quicker"
b=rows["ritual","boss"]
assert b["sickle_rank"]==5 and b["sickle_launches"]>0 and b["sickle_accepted_hits"]>0,b
assert b["damage"]>1.1*max(rows["contact","boss"]["damage"],rows["speed","boss"]["damage"]),"ritual does not inflict at least 10% greater accepted boss damage in the same interval"
print("checks: 3    failures: 0")
print("RESULT: ALL PASS (distinct style advantages)")
PY
fi
