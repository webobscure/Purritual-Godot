#!/usr/bin/env python3
"""D13-C3.1: in session telemetry, find the condition feral_combat_test counts as a stale
locomotion support: a paw with a support while the visual state is run/walk and the clip
phase is not a stance phase for that paw (telemetry: feet[p][3] lock, feet[p][4] _stance).
Prints each case with the previous state, so the transition that left it shows."""
import json
import sys

for path in sys.argv[1:]:
    d = json.load(open(path))
    prev = {}
    cases = []
    for r in d["ticks"]:
        for f in r["f"]:
            if f["corpse"]:
                continue
            p0 = prev.get(f["id"])
            if f["visual"] in ("run", "walk"):
                for paw, v in f["feet"].items():
                    if v[3] and not v[4]:
                        cases.append({"t": round(r["t"], 3), "serial": f["serial"], "paw": paw, "visual": f["visual"],
                                      "prev_visual": p0["visual"] if p0 else None, "age": round(f["age"], 3),
                                      "prev_age": round(p0["age"], 3) if p0 else None, "game": f["game"],
                                      "lock_kept": bool(p0 and p0["feet"][paw][3] and p0["feet"][paw][5] == v[5]),
                                      "step": v[6] if len(v) > 6 else ""})
            prev[f["id"]] = f
    kinds = {}
    for c in cases:
        k = f"{c['prev_visual']}>{c['visual']}"
        kinds[k] = kinds.get(k, 0) + 1
    print(f"{path.split('/')[-1]}: {len(cases)} stale ticks; by transition {kinds}")
    for c in cases[:12]:
        print("  ", c)
