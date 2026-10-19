# PURRITUAL — Art Direction & Visual Style Bible

Stage D12-A, 2026-10-18. Status: **proposal for review** — nothing in this document is
implemented yet unless it says so. The audit behind it is
`docs/reports/D12-A-VISUAL-AUDIT.md`; concept sheets are in `docs/art/concepts/` (SVG,
concept only, excluded from Godot import by `.gdignore`).

## 1. The one-sentence direction

**A storybook night ritual seen from a little above: soft, chunky shapes in deep moonlit
blues and violets, warmed by candle-gold where the cult lives, with cold violet for what
hunts it and red-orange only for what is about to hurt.**

*Stylized dark fantasy* gives the night, the ruins and the pit. *Occult whimsy* gives the
proportions — round, stubby, slightly too-big heads and hoods — and the jokes that live in
props and poses, never in noise. *Cat cult identity* is the thread through everything:
ears in silhouettes, paw and eye glyphs in the architecture, cats as idols, the cult's
gold as the colour of devotion.

What we already have that is on-direction and is the reference for everything else:

| Reference | Why |
|---|---|
| **C2 cats** (`assets/models/cats/c2_cat`) | the character bar: rigged, soft volumes, a coat shader with zones, readable species |
| **THE GREAT ONE** (`assets/models/great_one`) | the whimsy bar: a grumpy, round, pear-shaped god; warm key light on cream fur |
| **D11-UI grimoire cards** (`scripts/ui/ritual_card.gd`) | the colour and material bar for gold, parchment and serif type |
| **Ruins zone + ritual pit** | the environment bar: stone, glyph light, owl/cat statues with lit eyes |

## 2. Pillars

1. **Readable first.** At the gameplay camera (≈ 11.6 m up, 13.2 m back, 46° FOV) a
   1.3 m cultist is ~40 px tall at 720p. Every rule below is judged at that size first,
   close-ups second.
2. **Three temperatures.** Warm = the cult (player, pit, candles, UI). Cold violet =
   hostile. Red-orange = imminent damage. Nothing else may use red-orange.
3. **Shape before detail.** Each character is recognisable as a flat black silhouette from
   above. Detail is added only where it survives at gameplay distance.
4. **Soft, chunky, handmade.** Bevelled or smooth-shaded volumes, slightly exaggerated
   proportions; no hard boxes, no raw primitives, no photoreal textures.
5. **Glow is a privilege.** Bases are matte; only eyes, magic cores, runes, candles and
   telegraphs emit. If everything glows, nothing reads.
6. **The cat thread.** Every new asset carries at least one cat motif — ears, a paw, a
   slit pupil, a tail curl — subtle on enemies, open on the cult.

## 3. Colour palette

Swatch sheet: `docs/art/concepts/palette.svg`. Values are proposals to fold into
`scripts/core/palette.gd`; existing constants that already match are named.

### Night base (environment, ~70 % of a frame)

| Name | Hex | Use | Today |
|---|---|---|---|
| Dusk Indigo | `#1a1726` | deepest ground, shadows | grounds are `#12241c`–`#241d16` |
| Moss Night | `#1c2b25` | forest/swamp ground | `ZONE_FOREST_GROUND #12241c` (darker) |
| Violet Shade | `#2c2540` | graveyard, shadowed stone | |
| Moon Slate | `#45435a` | stone, ruins faces lit by the moon | `STONE` |
| Old Bark | `#3a2b2a` | trunks, logs, wood | `BARK` |
| Lit Stone | `#5b5671` | top faces catching moonlight | `STONE_LIGHT` |

### Ritual warmth (the cult, the player, the UI, ~20 %)

| Name | Hex | Use | Today |
|---|---|---|---|
| Ritual Gold | `#d6a85c` | trims, frames, sigils | `RitualCard.GOLD` |
| Gold Leaf | `#ffd985` | highlights, selected states | `RitualCard.GOLD_BRIGHT` |
| Ember | `#ff8f38` | pit glow, energy | `RITUAL_WARM` |
| Candle | `#ffbd5c` | candles, lanterns, warm key light | `CANDLE` |
| Cultist Robe | `#34253f` | player robe (warmer, lighter than today) | `PLAYER_ROBE` is a cold navy |
| Bone Cream | `#f2e3cc` | boss fur, parchment light, masks | `GREAT_ONE_BODY` |

### Arcane accents (gameplay signals, < 10 %)

| Name | Hex | Meaning |
|---|---|---|
| Hostile Violet | `#b86bff` | enemy cores and rims (`MAGIC_VIOLET` family) |
| Hostile Eyes | `#ff4f6d` | enemy eyes (default) |
| Danger | `#ff4a2e` | **only** telegraphs and damage-to-player |
| Spirit Teal | `#64ffcf` | spirit magic (Leash, Ghost cat, skeleton staff) |
| Soul Green | `#7dffa8` | XP and gains |
| Player Eyes | `#ffe08a` | the cultist's eyes and personal light |

### Value rules (the measurable part)

- Gameplay frames today average **0.08 luminance with 62–81 % near-black pixels**
  (audit §5). Target: **mean 0.12–0.16, near-black under 45 %**, measured on the same
  capture set.
- Ground under play stays between 12 % and 20 % value; characters sit at least 15 % value
  apart from the ground behind them, or carry a rim.
- Hue may be dark; value may not be. Darkness is made with hue (indigo, violet), not with
  black.

## 4. Characters

### Proportions

| Character | Height | Head/hood : body | Notes |
|---|---|---|---|
| Cultist | 1.3 m | 1 : 1.4 (hood is the head) | stubby, oversized hood |
| Cats | 0.45–0.7 m | as C2 | fixed — do not change without approval |
| Shadow Creature | 1.15 m | blob, ears ≈ 15 % of height | |
| Fast Shadow | 0.6 m tall, 1.4 m long | horizontal | the only low, long enemy |
| Skeleton Cultist | 1.35 m | mask 1 : 3 | taller than the player, narrower |
| Tiny Demon | 0.8 m | head 1 : 1.2 | small, wide hands |
| THE GREAT ONE | 4.6 m | as modelled | fixed |

### Silhouette rules

- **One defining shape per character, legible from above:** cultist = pointed eared hood
  with a gold brim; Shadow = round with ears and a ragged hem; Fast Shadow = long low
  streak; Skeleton = narrow robe + skull + staff orb; Demon = horns + big hands + sack.
- No two hostile types share both outline and eye colour.
- The player is the only character with gold in its silhouette.

### Geometry detail

- Characters: 1 500–4 000 triangles for enemies (they come in crowds, shared materials,
  no per-enemy lights — the D5 batching rules stay), 3 000–7 000 for the cultist; cats
  and boss as they are.
- Smooth-shaded, bevelled volumes; no visible faceting on characters at gameplay distance.
  Faceting is acceptable on rocks and ruins.
- Rigged models for the cultist and for any enemy whose motion matters to its reading
  (Fast Shadow, Tiny Demon); procedural motion is fine for the blob.

### Face and eyes

- **Eyes are the face.** Every character's eyes are visible from the gameplay camera:
  placed on the top-front of the head, slightly oversized, emissive for non-cats.
- Cultist: amber `#ffe08a`, always visible under the hood (today the brim hides them).
- Enemies: hostile pink-red by default; teal for spirit-casters; gold for the thief.
- Cats keep their shader eyes; the boss keeps its heavy-lidded amber.

### Animation style

- Squash and stretch on anticipation and impact, held a beat longer than physics would.
- Wind-ups read in the body first (rear back, swell), effects second.
- Secondary motion where cheap: hood tip, scarf/tail, ears.
- Gameplay timing never waits on animation (project rule); animation illustrates.

## 5. Materials

| Material | Rule |
|---|---|
| **Stone** | matte, roughness 0.85–0.95; two-tone by vertex colour (lit top, shadowed side); occasional glyph inlay in Ember or Spirit Teal; faceted is fine |
| **Fabric** | matte, roughness 0.9; soft rim (0.3–0.5) to separate from ground; gold trim as a separate emissive-free material (`#d6a85c`, roughness 0.5) |
| **Metal** | rare; antique gold, roughness 0.45, metallic 0.6; no chrome |
| **Fur** | C2 coat shader for cats (fixed); the boss's own warm-key setup (fixed); no fur on other characters |
| **Bone** | Bone Cream, roughness 0.7, a faint warm rim — never pure white |
| **Magical surfaces** | unshaded or emissive cores only; one emissive colour per object; energy 2–5; no emissive on large surfaces (the swamp mushroom caps today break this) |
| **Shadow bodies** | matte near-black violet `#1a1230` family with rim 0.5 and a small inner core glow — the existing `EnemyView` material is already this |

Keep everything in the shared `Resources` cache; new shaders only where a material cannot
be built from `StandardMaterial3D` (the cat coat is the precedent).

## 6. Lighting

| Layer | Today | Direction |
|---|---|---|
| Ambient | blue `#5c6b99`, energy 0.72; SSAO 1.3 | keep the hue, raise energy ~25–35 %, lower SSAO to ~0.9 so crevices do not swallow characters |
| Moonlight | cool directional key | keep; it is the "night" — add a little more intensity on top faces (Lit Stone) |
| Ritual light | pit light + per-zone candles | the warm pole of every frame; candle clusters at paths and ruins as navigation |
| Player | personal amber omni, 3.4 m | keep, slightly larger (4–4.5 m) and warmer; it is how the player finds themself |
| Enemies | rim + violet emission, no lights | keep (crowd cost); raise rim 0.55 → 0.7 so they separate from the ground |
| Boss | own warm fur key; pit fur-light | keep; the boss is already the best-lit thing on screen |
| Fog | violet-grey, density 0.03 | keep, tint slightly toward violet; it is what makes the forest a backdrop |
| Tonemap / grade | filmic, white 1.6, sat 1.1, contrast 1.06 | try exposure +0.2 and a gentle lift of shadows before touching anything else |

Rule: **no gameplay-relevant thing may be darker than the ground behind it** — the
cultist today is (navy robe on dark ground).

## 7. Environment

- **Architectural language:** low, heavy, round-shouldered stone; menhirs with cat-ear
  tops; arches with a paw or eye keystone; everything slightly leaning, as if the
  clearing had been dug out of an older cult's ruins.
- **Ritual structures:** the pit is the centre of gravity; around it, offering bowls,
  cat idols (sitting, tail-curled), rune stones with Ember inlay, candle clusters.
- **Props:** fewer, larger, clearer. Replace raw cylinders (logs, stumps) with bevelled
  pieces with an end-grain face; group small props into readable clusters with a light.
- **Ground:** vertex-coloured noise in two or three values per zone; worn paths a value
  step lighter; no large flat discs with visible polygon rims.
- **Decorative density:** the play ring inside the clearing stays sparse (readability);
  density rises with distance from the pit; every 6–8 m of path gets one landmark.
- **Occlusion:** anything taller than 2.5 m that can stand between camera and player must
  fade (the dithered fade exists — it needs to start earlier and go further).
- **Per-zone identity** (from the 2D build, kept): forest green, swamp sick-lime and rose,
  graveyard blue-grey, ruins gold — each zone gets one hero landmark and one accent light
  colour, and nothing in it glows brighter than its candles.

## 8. VFX

| Signal | Colour | Shape | Rule |
|---|---|---|---|
| Player hits | Gold Leaf / Ember sparks | short arcs away from the player | small; capped per frame (exists) |
| Enemy wind-up | Danger ring / line on the ground | grows to the strike's reach | the only red-orange on the ground |
| Boss telegraph | Danger, inset with the phase aura | the wedge, not a box | should look like a rune being drawn |
| Enemy death | enemy's accent ring + puff | flat, quick | already good |
| Spirit (Leash, Ghost) | Spirit Teal | threads, wisps | keep |
| Gains (XP, energy) | Soul Green / Ember | motes that fly to the HUD | keep |
| Damage numbers | ivory, gold for strong | stacked | merge or thin out in crowds |

Glow: bloom stays subtle (glow 0.6, bloom 0.2); emissive energy 2–5. Particles: soft
circles and glyph sprites, no generic sparkle textures, pooled (exists).

## 9. UI compatibility

D11-UI is the reference: parchment, antique gold, serif titles, ritual circles. Rules for
the rest of the UI:

- HUD keeps the engine sans font for numbers; labels may move to the serif for titles only.
- Pause panel, victory/defeat banners and the boss bar adopt the gold frame and parchment
  tone (today they are plain `StyleBoxFlat`).
- In-world UI colours follow §3 meanings (gold = ours, violet = hostile, red-orange =
  danger).
- Backlog items `D11-UI-POLISH` (icons, card spacing, hint contrast, long Blessing text)
  stay where they are.

## 10. Do / don't

| Do | Don't |
|---|---|
| exaggerate the hood, the ears, the eyes | add detail that disappears at 40 px |
| warm the cult, cool the enemies | use red-orange for anything that is not danger |
| darken with hue | darken with black |
| give each enemy one unmistakable shape | reuse one blob with different colours |
| fade occluders early | let a pine or a mausoleum hide the player |
| keep crowds batched (shared meshes/materials, no per-enemy lights) | add a light, a shader or a transparent material per enemy |
| keep cats and the boss as they are | restyle C2 cats without explicit approval |
