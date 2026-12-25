#!/usr/bin/env python3
"""D13-C2 transition cost from windowed --measure sessions (no MovieWriter).
usage: measure_feral_c2.py session.json [...]  -> table per file and category.
Per physics tick: summed presentation sampling CPU of all Feral (us, Time.get_ticks_usec
around each sample), split by what the pack is doing. Per frame: frame interval, Godot's
physics/process monitors and viewport render CPU (whole scene). First 2 s excluded."""
import json
import sys


def stats(v):
    if not v:
        return None
    s = sorted(v)
    return {"n": len(s), "mean": round(sum(s) / len(s), 3), "p95": round(s[int(.95 * (len(s) - 1))], 3), "max": round(s[-1], 3)}


def category(states, corpses):
    if corpses >= 3: return "deaths>=3"
    if corpses >= 2: return "deaths>=2"
    if corpses == 1: return "death"
    if states.get("hit", 0): return "hit"
    if states.get("attack", 0): return "attack"
    return "chase/idle"


out = {}
for path in sys.argv[1:]:
    d = json.load(open(path))
    ticks = {}
    for r in d["ticks"]:
        if r["t"] < 2: continue
        states = {}
        corpses = 0
        overlay = 0
        for f in r["f"]:
            states[f["visual"]] = states.get(f["visual"], 0) + 1
            corpses += 1 if f["corpse"] else 0
            if f["visual"] != "hit" and f["overlay"] < .6 and not f["corpse"]: overlay += 1
        if overlay and not states.get("hit"): states["hit"] = overlay      # hit inside attack/run
        cat = category(states, corpses)
        ticks.setdefault(cat, []).append(sum(f["us"] for f in r["f"]) / 1000.0)
    frames = {}
    for fr in d["frames"]:
        if fr["t"] < 2: continue
        cat = category(fr["states"], fr["corpses"])
        frames.setdefault(cat, {"frame_ms": [], "physics_ms": [], "render_cpu_ms": []})
        for k in ("frame_ms", "physics_ms", "render_cpu_ms"): frames[cat][k].append(fr[k])
    gpu = [fr["render_gpu_ms"] for fr in d["frames"]]
    res = {"count": d["count"], "seconds": round(d["seconds"], 1), "lives": d["lives"], "packs": d["packs"],
           "gpu_timing_available": any(g > 0 for g in gpu)}
    for cat in ["chase/idle", "attack", "hit", "death", "deaths>=2", "deaths>=3"]:
        res[cat] = {"pose_cpu_ms_per_tick": stats(ticks.get(cat, [])),
                    **{k: stats(v) for k, v in frames.get(cat, {}).items()}}
    out[path.split("/")[-1]] = res
    print(f"\n{path.split('/')[-1]}  ({d['count']} Feral, {res['seconds']} s, packs {d['packs']}, GPU timing {'yes' if res['gpu_timing_available'] else 'unavailable'})")
    print(f"  {'category':11s} {'ticks':>5s} {'pose ms mean/p95/max':>22s} {'frames':>6s} {'frame ms mean/p95/max':>24s} {'physics ms mean/p95':>20s} {'render CPU ms mean/p95':>22s}")
    for cat in ["chase/idle", "attack", "hit", "death", "deaths>=2", "deaths>=3"]:
        p = res[cat]["pose_cpu_ms_per_tick"]
        f = res[cat].get("frame_ms")
        ph = res[cat].get("physics_ms")
        rc = res[cat].get("render_cpu_ms")
        if not p: continue
        print(f"  {cat:11s} {p['n']:5d} {p['mean']:7.3f}/{p['p95']:6.3f}/{p['max']:6.3f}  {f['n'] if f else 0:6d} "
              f"{(f'{f[chr(109)+chr(101)+chr(97)+chr(110)]:7.2f}/{f[chr(112)+chr(57)+chr(53)]:6.2f}/{f[chr(109)+chr(97)+chr(120)]:6.2f}') if f else '':>24s} "
              f"{(f'{ph[chr(109)+chr(101)+chr(97)+chr(110)]:7.3f}/{ph[chr(112)+chr(57)+chr(53)]:6.3f}') if ph else '':>20s} "
              f"{(f'{rc[chr(109)+chr(101)+chr(97)+chr(110)]:7.3f}/{rc[chr(112)+chr(57)+chr(53)]:6.3f}') if rc else '':>22s}")
if "--json" in sys.argv:
    pass
json.dump(out, open("/dev/stdout", "w") if False else open(sys.argv[1].rsplit("/", 1)[0] + "/transition_cost_summary.json", "w"), indent=1)
