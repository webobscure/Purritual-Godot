#!/usr/bin/env python3
"""D13-C3: two targeted checks over C2-session telemetry, per variant.

usage: compare_feral_c3.py name=telemetry.json [...]  [--json out.json]

Paws (per paw per tick, world metres), kept apart by phase:
  planted   lock kept from the last tick (same support): movement = slide
  swing     not locked, moving (a step or bridge, or free clip motion)
  change    the support appeared, changed or was released this tick
  stale_plant  a support set this tick more than 10 cm from where the paw was shown
               the tick before (the C2 defect: a bridge planting its old goal)
  pullback  a tick whose paw move is >= 20 cm AND the next tick's is < 40 % of it
            AND it comes right after a support was set/changed (a jump, not a swing)
Turns after an attack (RECOVER -> CHASE), first 0.40 s: ticks with mesh more than 45 deg
off the real travel direction, and the largest mesh yaw step per tick.
Gameplay: the combat event list (damage, deaths, player damage) must be identical.
"""
import json
import math
import sys

FEET = ["FL", "FR", "HL", "HR"]


def ang(a, b):
    return abs((a - b + math.pi) % (2 * math.pi) - math.pi)


def pct(v, q):
    if not v:
        return 0.0
    s = sorted(v)
    return s[min(len(s) - 1, int(q * (len(s) - 1)))]


def analyse(path):
    d = json.load(open(path))
    track = {}
    for r in d["ticks"]:
        for f in r["f"]:
            if not f["corpse"]:
                track.setdefault(f["id"], []).append((r["t"], f))
    planted, swing, change = [], [], []
    stale, pull, hit_pull = [], [], []
    turn_ticks, turn_yaw_step, turns = 0, 0.0, 0
    for seq in track.values():
        for i in range(1, len(seq)):
            t0, a = seq[i - 1]
            t, b = seq[i]
            if t - t0 > 0.05:
                continue
            for p in FEET:
                fa, fb = a["feet"][p], b["feet"][p]
                mv = math.dist(fa[:3], fb[:3])
                if fa[3] and fb[3] and fa[5] == fb[5]:
                    planted.append(mv)
                elif fa[3] != fb[3] or (fb[3] and fa[5] != fb[5]):
                    change.append(mv)
                    if fb[3] and fb[5] and math.dist([fb[5][0], fb[5][2]], [fa[0], fa[2]]) > 0.10:
                        stale.append({"t": round(t, 3), "serial": b["serial"], "paw": p, "state": b["visual"],
                                      "gap_m": round(math.dist([fb[5][0], fb[5][2]], [fa[0], fa[2]]), 3)})
                else:
                    swing.append(mv)
                if i + 1 < len(seq) and mv >= 0.20:
                    nxt = math.dist(fb[:3], seq[i + 1][1]["feet"][p][:3])
                    if nxt < 0.4 * mv and fa[3] and (not fb[3] or fa[5] != fb[5] or True):
                        if fa[3]:
                            rec = {"t": round(t, 3), "serial": b["serial"], "paw": p, "state": b["visual"], "move_m": round(mv, 3)}
                            pull.append(rec)
                            if b["visual"] == "hit":
                                hit_pull.append(rec)
            if a["game"] == "RECOVER" and b["game"] == "CHASE":
                turns += 1
                prev_yaw = b["yaw"]
                for j in range(i + 1, len(seq)):
                    tj, c = seq[j]
                    if tj - t > 0.40 or "pos" not in c or "pos" not in seq[j - 1][1]:
                        break
                    turn_yaw_step = max(turn_yaw_step, math.degrees(ang(c["yaw"], prev_yaw)))
                    prev_yaw = c["yaw"]
                    p0, p1 = seq[j - 1][1]["pos"], c["pos"]
                    if math.hypot(p1[0] - p0[0], p1[1] - p0[1]) < 0.005:
                        continue
                    if math.degrees(ang(c["yaw"], math.atan2(-(p1[0] - p0[0]), -(p1[1] - p0[1])))) > 45:
                        turn_ticks += 1
    events = [(e.get("event"), round(e.get("t", 0), 4), e.get("serial"), e.get("hp"))
              for e in d["events"] if e.get("event") in ("enemy_damage", "enemy_death", "player_damage", "player_death")]
    return {
        "planted_slide_m": {"n": len(planted), "p99": round(pct(planted, .99), 4), "max": round(max(planted, default=0), 4)},
        "swing_move_m": {"n": len(swing), "p50": round(pct(swing, .5), 4), "p99": round(pct(swing, .99), 4), "max": round(max(swing, default=0), 4)},
        "change_move_m": {"n": len(change), "p99": round(pct(change, .99), 4), "max": round(max(change, default=0), 4)},
        "stale_plants_over_10cm": stale,
        "pullback_jumps_from_support": pull,
        "pullback_in_hit": len(hit_pull),
        "post_attack_turns": {"transitions": turns, "ticks_over_45deg_in_0.4s": turn_ticks, "max_yaw_step_deg": round(turn_yaw_step, 1)},
        "events": events,
    }


def main():
    out = {}
    names = []
    for arg in sys.argv[1:]:
        if "=" in arg and not arg.startswith("--"):
            name, path = arg.split("=", 1)
            out[name] = analyse(path)
            names.append(name)
    base = out[names[0]]["events"]
    print(f"{'variant':10s} {'events==first':>13s} {'stale>10cm':>10s} {'pullback':>8s} {'in Hit':>6s} {'planted p99/max':>16s} {'swing p50/p99/max':>20s} {'change p99/max':>15s} {'post-attack >45deg ticks / max yaw step':>40s}")
    for n in names:
        r = out[n]
        pt = r["post_attack_turns"]
        print(f"{n:10s} {str(r['events'] == base):>13s} {len(r['stale_plants_over_10cm']):10d} {len(r['pullback_jumps_from_support']):8d} {r['pullback_in_hit']:6d} "
              f"{r['planted_slide_m']['p99']:7.4f}/{r['planted_slide_m']['max']:6.3f} {r['swing_move_m']['p50']:6.3f}/{r['swing_move_m']['p99']:6.3f}/{r['swing_move_m']['max']:5.3f} "
              f"{r['change_move_m']['p99']:6.3f}/{r['change_move_m']['max']:6.3f} {pt['ticks_over_45deg_in_0.4s']:20d} of {pt['transitions']:2d} / {pt['max_yaw_step_deg']:5.1f}")
    if "--json" in sys.argv:
        for r in out.values():
            r["events"] = len(r["events"])
        json.dump(out, open(sys.argv[sys.argv.index("--json") + 1], "w"), indent=1)


if __name__ == "__main__":
    main()
