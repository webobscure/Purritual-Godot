# 051 — Orange Cat / Рыжий кот

This species retains its original numbers and ordinary uncommon share: 130/305
px/s movement/flight, difficulty 0.35, 5 base energy, 60 spawn weight, ordinary
carry/throw multipliers, curious/chaotic/aggressive temperaments. Forest has its
existing 1.3 preference; no forced roll or new spawn stream is added.

An Orange that actually flees winds up its own ability clock (0.7–1.2 game
seconds of chase, drawn from the cat's own ability RNG), then runs a short
0.34 s committed rush at 1.38× its variance-adjusted flight speed. The real
CharacterBody3D steering and solid collision still apply. It rests motionless in
the existing tired state for 1.15 s; a longer ordinary fatigue interval or the
Purring Snare extension wins. The familiar tired pose and pool identify the
catch window. There is no teleport, clipping, hidden invulnerability or altered
E distance/wind-up. A captured/thrown/rescued Orange resets its ability, not its
identity, grace or reward. Pausing stops its clocks.

The C2 rig uses its own original UV-baked tabby coat against the existing shader
(and keeps the original orange fur/marking/green eyes). The bake is reproducible
with `tools/make_orange_tabby.py`, a development-only numpy/Pillow tool; the
runtime just loads the small PNG. Its unique engraved folio uses actual stamps.

Only an accepted offering grants the existing deterministic Speed Surge (+25%
movement speed for 12 game seconds, replacing the same timed modifier). A
capture, miss, pause, or ability event itself never grants energy or haste.
Headless checks measure actual input, Health/ownership/receipts, clock and
projected gameplay geometry; they are not native GPU/subjective art validation.
