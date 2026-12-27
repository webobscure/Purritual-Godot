# 063 — The Second Pounce / Второй прыжок

The staged Bengal Huntress changes phase at **55% HP** through the existing
accepted `Health` damage signal. Original phase I and the primary jump in
phase II retain the exact 062 0.96 s ground notice, 0.52 s flight (1.55 m apex),
2.30 m radius, 1.15 s recovery and one point of accepted damage. A primary
that was committed before the threshold stays a single primary, including
its original amber claw engraving; phase change does not alter its snapshot.
Phase II moves at 2.55 m/s (phase I 2.45), with a 1.8 s between-sequence wait.

Only a **newly committed** phase-II primary may complete one follow-up. Its
mark is removed at the first touchdown, then the entire 1.15 s recovery must
finish. If the player remains within 6 m, the controller plans a new legal
landing and publishes a new, distinct blue-green disc with six inward
chevrons and a hexagon. If range or physical planning fails, the chain ends.
The secondary has its own fixed target/shape/wound snapshot: 1.10 s notice,
0.60 s flight at 2.0 m apex, 2.05 m radius, 1.45 s recovery. It also deals only
one damage if and when stock Health accepts the single grounded overlap.
There is no third hit, no continuous floor hazard, no automatic counter
against a player who already outran it, and no move/attack hidden in a phase
change. Both outlines are exact physical damage footprints, not decorative
rings. Pausing pauses the old clock; invalidation, defeat, kill and restart
clear the committed plan and any pending follow-up; no deferred damage.

`counter_pounce` is the bilingual terminal-recap wound ID. The same original
Bengal model uses the standard brace, release and recovery states with actual
per-commit timings. No damage comes from animation callbacks. The staged
trial remains explicit-only; ordinary roster release belongs to 064.

The `bengal_counterjump_journey` gate runs the actual F5 staged encounter
in EN seed42 / RU seed83 at 850×480. Test setup positions are established
before a primary commitment. Reaction and evasion are actual movement input,
no dash or perk. It also exercises real accepted/rejected Health on both
landings, full hidden primary recovery, distinct geometry, pause on both
secondary states, late physical cancellation, outranging the chain, localized terminal wound,
and ordinary restart (including mid-secondary flight). These are physical/headless geometry checks, not a native
GPU screenshot or a subjective claim about visual attractiveness.
