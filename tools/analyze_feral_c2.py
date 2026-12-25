#!/usr/bin/env python3
"""D13-C2: measurements from a combat-session telemetry file (tests/feral_c2_session.gd).

usage: analyze_feral_c2.py telemetry.json [--json out.json]
Prints, with timestamps (session game time, s): run cadence, mesh-facing lag against real
travel, visual state flapping, planted-paw slide and forced support releases, single-tick
paw pops, attack facing at release, hit coalescing and death transitions.
"""
import json
import math
import sys
from collections import defaultdict

RUN_SPEED = 1.3953488372093024
FEET = ["FL", "FR", "HL", "HR"]


def ang(a, b):
    return abs((a - b + math.pi) % (2 * math.pi) - math.pi)


def pct(values, q):
    if not values:
        return None
    s = sorted(values)
    return s[min(len(s) - 1, int(q * (len(s) - 1)))]


def main():
    data = json.load(open(sys.argv[1]))
    ticks = data["ticks"]
    out = {"file": sys.argv[1], "seconds": data["seconds"], "lives": data["lives"], "packs": data["packs"]}
    track = defaultdict(list)                 # adapter id -> [(t, row-level info, snap)]
    for row in ticks:
        for f in row["f"]:
            track[f["id"]].append((row["t"], row, f))

    lag_run, lag_streaks, run_rates = [], [], []
    flaps, slides, forced, pops, attacks, hit_rows, deaths = [], [], [], [], [], [], []
    for fid, seq in track.items():
        streak = None
        last_change = None
        for i in range(1, len(seq)):
            t0, r0, a = seq[i - 1]
            t, r, b = seq[i]
            dt = t - t0
            if dt <= 0 or dt > 0.05:
                continue
            # --- facing lag vs real travel, while running ------------------------------
            if "pos" in a and "pos" in b and b["visual"] == "run" and b["speed"] > 1.0:
                dx, dz = b["pos"][0] - a["pos"][0], b["pos"][1] - a["pos"][1]
                travel_yaw = math.atan2(-dx, -dz)
                lag = math.degrees(ang(b["yaw"], travel_yaw))
                lag_run.append(lag)
                run_rates.append(b["speed"] / RUN_SPEED)
                if lag > 45:
                    streak = streak or {"id": fid, "serial": b["serial"], "from": t0, "max": 0}
                    streak["max"] = max(streak["max"], lag)
                    streak["to"] = t
                if lag > 45 and streak is not None:
                    streak.setdefault("visual", set()).add(b["visual"])
                    streak["knock_max"] = max(streak.get("knock_max", 0), b.get("knock", 0))
                if lag <= 45 and streak:
                    lag_streaks.append(streak)
                    streak = None
            # --- visual state changes ---------------------------------------------------
            if a["visual"] != b["visual"]:
                if last_change is not None and t - last_change[0] < 0.15 and {a["visual"], last_change[1]} <= {"walk", "run", "idle"}:
                    flaps.append({"t": round(t, 3), "serial": b["serial"], "seq": f"{last_change[1]}>{a['visual']}>{b['visual']}",
                                  "held_s": round(t - last_change[0], 3), "speed": round(b["speed"], 2)})
                last_change = (t, a["visual"])
            # --- paws ----------------------------------------------------------------------
            body = (0.0, 0.0)
            if "pos" in a and "pos" in b:
                body = (b["pos"][0] - a["pos"][0], b["pos"][1] - a["pos"][1])
            for p in FEET:
                fa, fb = a["feet"][p], b["feet"][p]
                move = math.hypot(fb[0] - fa[0], fb[2] - fa[2])
                rel = math.hypot(fb[0] - fa[0] - body[0], fb[2] - fa[2] - body[1])
                bridging = len(fb) > 6 and fb[6] != ""
                if fa[3] and fb[3] and fa[5] == fb[5] and not bridging:
                    slides.append(move)              # same world support kept, no bridge shown: true slide
                if fa[3] and fb[3] and fa[5] != fb[5]:
                    forced.append({"t": round(t, 3), "serial": b["serial"], "paw": p, "state": b["visual"],
                                   "kind": "relocked same tick", "jump_m": round(move, 4)})
                if fa[3] and not fb[3] and fb[4] and b["visual"] == a["visual"] and b["visual"] in ("run", "walk", "idle", "attack"):
                    forced.append({"t": round(t, 3), "serial": b["serial"], "paw": p, "state": b["visual"], "jump_m": round(move, 4)})
                # A pop is a one-tick SPIKE: this tick's paw step is >= 8 cm and at least 2.5x
                # both neighbouring steps (swing is fast but continuous; a pop is not).
                if 2 <= i < len(seq) - 1:
                    z = seq[i - 2][2]["feet"][p]
                    n = seq[i + 1][2]["feet"][p]
                    before_step = math.hypot(fa[0] - z[0], fa[2] - z[2])
                    after_step = math.hypot(n[0] - fb[0], n[2] - fb[2])
                    step3 = math.dist(fa[:3], fb[:3])
                    if step3 >= 0.08 and step3 >= 2.5 * max(before_step, after_step, 0.01) and not a["corpse"]:
                        pops.append({"t": round(t, 3), "serial": b["serial"], "paw": p, "state": f"{a['visual']}>{b['visual']}",
                                     "jump_m": round(step3, 3), "neighbours_m": [round(before_step, 3), round(after_step, 3)],
                                     "body_speed": round(b["speed"], 2), "knock": round(b.get("knock", 0), 2),
                                     "yaw_step_deg": round(math.degrees(ang(a["yaw"], b["yaw"])), 1),
                                     "relocked": bool(fa[3] and fb[3] and fa[5] != fb[5])})
            # --- attack release -----------------------------------------------------------
            if "strikes" in a and "strikes" in b and b["strikes"] > a["strikes"]:
                attacks.append({"t": round(t, 3), "serial": b["serial"], "outcome": b["last_strike"],
                                "mesh_vs_aim_deg": round(math.degrees(ang(b["yaw"], b["aim"])), 1),
                                "visual": b["visual"], "clip_pos": round(b["clip_pos"], 3), "hp": b.get("hp")})
            # --- death --------------------------------------------------------------------
            if not a["corpse"] and b["corpse"]:
                jump = max(math.hypot(b["feet"][p][0] - a["feet"][p][0], b["feet"][p][2] - a["feet"][p][2]) for p in FEET)
                yjump = max(abs(b["feet"][p][1] - a["feet"][p][1]) for p in FEET)
                deaths.append({"t": round(t, 3), "serial": b["serial"], "from_visual": a["visual"], "from_game": a["game"],
                               "paw_xz_jump_m": round(jump, 4), "paw_y_jump_m": round(yjump, 4)})
        if streak:
            lag_streaks.append(streak)

    # --- hits: the presentation's own hit counter, and what it did the same tick ----------
    for fid, seq in track.items():
        prev_hit_t = None
        for i in range(1, len(seq)):
            t0, r0, a = seq[i - 1]
            t, r, b = seq[i]
            if b.get("hits_seen", 0) > a.get("hits_seen", 0):
                new_hit = (b["visual"] == "hit" and a["visual"] != "hit") or (b["overlay"] < a["overlay"])
                hit_rows.append({"t": round(t, 3), "serial": b["serial"], "game": b["game"], "visual_before": a["visual"],
                                 "visual_after": b["visual"], "new_reaction": bool(new_hit),
                                 "since_prev_s": round(t - prev_hit_t, 3) if prev_hit_t is not None else None,
                                 "knock": round(b.get("knock", 0), 2)})
                prev_hit_t = t
    lag_streaks = [dict(s, visual=sorted(s.get("visual", []))) for s in lag_streaks if s.get("to", s["from"]) - s["from"] >= 0.1]
    out["run"] = {"samples": len(run_rates), "rate_median": pct(run_rates, .5), "rate_p95": pct(run_rates, .95),
                  "rate_max": max(run_rates) if run_rates else None,
                  "facing_lag_deg_median": pct(lag_run, .5), "facing_lag_deg_p95": pct(lag_run, .95),
                  "facing_lag_deg_max": max(lag_run) if lag_run else None,
                  "lag_over_45_share": (sum(1 for v in lag_run if v > 45) / len(lag_run)) if lag_run else None,
                  "lag_streaks_over_45_ge_0.1s": [{**s, "from": round(s["from"], 3), "to": round(s["to"], 3), "max": round(s["max"], 1)} for s in lag_streaks]}
    out["flaps_under_0.15s"] = flaps
    out["planted_paw_slide_m"] = {"samples": len(slides), "median": pct(slides, .5), "p99": pct(slides, .99),
                                  "max": max(slides) if slides else None}
    out["forced_support_releases"] = forced
    out["paw_pops_over_10cm_tick"] = pops
    out["attacks"] = attacks
    out["hits"] = hit_rows
    out["deaths"] = deaths
    text = json.dumps(out, indent=1)
    if "--json" in sys.argv:
        open(sys.argv[sys.argv.index("--json") + 1], "w").write(text + "\n")
    # summary
    r = out["run"]
    print(f"run samples {r['samples']}  playback rate median {r['rate_median']:.2f} p95 {r['rate_p95']:.2f} max {r['rate_max']:.2f}")
    print(f"facing lag vs travel: median {r['facing_lag_deg_median']:.1f} p95 {r['facing_lag_deg_p95']:.1f} max {r['facing_lag_deg_max']:.1f} deg;"
          f" >45 deg {100 * r['lag_over_45_share']:.1f}% of run ticks; streaks>=0.1s {len(r['lag_streaks_over_45_ge_0.1s'])}")
    for s in r["lag_streaks_over_45_ge_0.1s"][:12]:
        print("  lag streak", {k: (round(v, 3) if isinstance(v, float) else v) for k, v in s.items() if k != "id"})
    print(f"locomotion flaps (<0.15s): {len(flaps)}")
    for f in flaps[:10]:
        print("  flap", f)
    sl = out["planted_paw_slide_m"]
    print(f"planted paw slide per tick: median {sl['median']} p99 {sl['p99']} max {sl['max']}  (samples {sl['samples']})")
    print(f"forced support releases: {len(forced)}; max jump {max([x['jump_m'] for x in forced], default=0)}")
    print(f"paw spikes (>=8cm and >=2.5x neighbours): {len(pops)}; by state {dict((k, sum(1 for p in pops if p['state']==k)) for k in sorted(set(p['state'] for p in pops)))}")
    big = [p for p in pops if p["jump_m"] >= 0.15]
    print(f"  of them >=15cm: {len(big)}; relocked {sum(1 for p in pops if p['relocked'])}; with mesh yaw step >2 deg {sum(1 for p in pops if p['yaw_step_deg'] > 2)}; with knockback>0.5 {sum(1 for p in pops if p['knock'] > .5)}")
    fr = defaultdict(int)
    for f in forced:
        fr[f["state"]] += 1
    print(f"  relocks by state {dict(fr)}; >=10cm {sum(1 for f in forced if f['jump_m'] >= .1)}")
    for p in pops[:10]:
        print("  pop", p)
    oc = defaultdict(int)
    for a in attacks:
        oc[a["outcome"]] += 1
    print(f"strikes {len(attacks)} {dict(oc)}; mesh vs aim at release: max {max([a['mesh_vs_aim_deg'] for a in attacks], default=0)} deg;"
          f" visual at release {sorted(set((a['visual'], a['clip_pos']) for a in attacks))[:6]}")
    nr = [h for h in hit_rows if h["new_reaction"]]
    co = [h for h in hit_rows if h["new_reaction"] is False]
    print(f"hits {len(hit_rows)}: new reaction {len(nr)}, coalesced {len(co)}; game states {dict((k, sum(1 for h in hit_rows if h['game']==k)) for k in set(h['game'] for h in hit_rows))}")
    print(f"  coalesced by visual {dict((k, sum(1 for h in co if h['visual_before']==k)) for k in set(h['visual_before'] for h in co))}; min interval {min([h['since_prev_s'] for h in hit_rows if h['since_prev_s']], default=None)}")
    print(f"deaths {len(deaths)}; from {[d['from_visual'] for d in deaths]}; max paw jump xz {max([d['paw_xz_jump_m'] for d in deaths], default=0)} y {max([d['paw_y_jump_m'] for d in deaths], default=0)}")


if __name__ == "__main__":
    main()
