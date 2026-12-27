# Roadmap 085 — threat readability in a crowded field

Visual hierarchy only. No collision, layout, path, spawn, attack, damage,
catch candidate, value/merge/bank, eligibility or gameplay RNG changes.

- Low cover in the actual decorative render mesh, after the unchanged seeded
  layout plan: grass 44%, dry grass 44%, reeds 32%, small non-solid mushroom
  60%, four walkable crossroad mosaics 28% of their previous vertical
  extent. Original horizontal shape, positions, colors, transforms, random
  draws and batch counts stay the same. A collider-bearing kind is never
  lowered; the actual solid obstacle retains the same visible geometry.
  Arena's small visual grass cones use the same height factor after their
  original random sample. Crossroad art now sits below the ground-level
  target reticle (0.043–0.048 m vs original reticle lift 0.075 m).
- Marsh Lantern's real fixed warning is amber/open-dashed, active danger
  coral/continuous with warm crossed hatching, and inactive remnant muted.
  Dark backing lies only **inside** the exact original outer 1.10 m radius
  and follows precisely the warning/live lifecycle. The bright boundary,
  backing, catch cue and normal terrain still depth-test; no x-ray nodes,
  fake expanded hitbox or new HUD. Existing Rootsnare's separately designed
  full safety warning remains unchanged, with the original actual world LOS
  and blocked-wall protection code.
- Four open catch brackets retain exact .58 m candidate radius and choice
  semantics; the shared mesh now has a locally dark inner band and bright
  outer edge, no extra node. During reduced motion the existing candidate
  tint is steady. Catch/windup/outcome lifetime still follows actual input
  and game state.
- The XP sphere remains the same existing faceted mesh, original scale by
  merged value and exact positions/attraction/banking. Cool turquoise ink
  and subtler pale merge distinguish loot from warm hazards without bright
  white glare. Reduced motion stops cosmetic bob and pulse; normal bob
  amplitude is 0.045 m. The existing inline MultiMesh loop submits exact
  transform/tint without per-orb script dispatch or extra normal state;
  its optional diagnostic capture is used only by the headless tests.

## Verification

- `tests/threat_layers_test.tscn`: compare actual merged geometry to the
  original parts in all 8 lowered non-solid kinds and 9 solids, exact XZ
  shape/position, Y-only transformation, prospective collider guard,
  contrast, warm/cool palette, brightness and reduced motion. Verify exact
  original XP size formula and pulled/static transforms.
- `tools/ci/test-threat-layers.sh`: configured real F5 seeds 42 EN / 83 RU,
  independent disposable profiles. Actual stock player walks along generated
  native swamp route, no teleport. Explicit ordinary actor placement fixture
  and a tired cat isolate the composition; waves and normal cat spawning
  isolated. After actual tired pose/candidate setup, cat's physics is held
  stationary in this diagnostic composition (otherwise a stock tired cat
  correctly flees E range), then restored after the genuine E capture. This
  is not a claim of natural pursuit. A real released Marsh Lantern starts its own locked warning and
  progresses to active. Accepted ordinary shadow Enemy Health defeats create
  real merged XP via the existing ledger/field; no fake visual loot. Real
  stock E candidate and actual cat capture after samples. 800×600, 850×480,
  1280×720 and reduced on/off in both warning/live phases. Project actual
  retained mesh triangles/AABBs using real camera; check precise extent,
  depth flags, visible mesh/batch identities, actual CPU transforms/
  tint, screen containment, projected rim width, real cat/XP footprint,
  separate cat reticle and hazard, and no hurt outside the real boundary.
- No GPU screenshot claim: the headless renderer's MultiMesh transform
  getter returns identity even for valid submitted instances. The driver
  validates actual live decor batch mesh identity/count against unchanged
  deterministic placement plan, projects those authored transforms and
  uses the exact CPU draw submissions captured from the actual live field
  and visible MultiMesh, not a mock rendering or fake actor.
- Existing XP conservation/banking, Marsh behavior and catch readability
  suites remain independent regression gates. Old real Marsh journey
  includes crossing active radius, accepted wound provenance, pause, fade,
  removal and restart.
