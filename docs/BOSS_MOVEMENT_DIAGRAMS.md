# 072 — Movement sketches in revealed divinity folios

A small, original top-down diagram appears under the five divinity index rows **only on a discovered boss's page**. It uses otherwise unused index space, retains the engraved portrait, terrain preferences, warning, prose, stamps and reading controls. It is not a new pause owner, interactive minigame, attack authority, or a new kind of archive mark. Unrevealed or non-divinity pages clear the prior diagram ID, shapes and every caption; they do not disclose the boss's shape.

The header deliberately says **“Example arrows · follow live marks”**. The filled outlined shape is the actual geometric attack mark, and the light arrow is an illustrative movement away from its harm footprint before contact. The diagrams do not promise safety in a live arena: player radius, terrain, other attacks, current timing, and actual committed direction matter. No green “guaranteed safe” regions or tracking arrows are displayed. The boss-body outline is separate from the attack shape; the Bengal landing marker is not a preview of its body during flight.

## Actual geometry

| Divinity | Sketch |
| --- | --- |
| Great One | Actual **rectangular** grounded BoxShape3D, not the 2D reference wedge. Reach 7.2 m, front edge at body radius 3.0 m, marked depth 4.2 m and width 2×7.2×sin(0.62/2) ≈ 4.39 m. An example lateral step leaves the entire rectangle plus player-body clearance. |
| Veiled Oracle | Inner disc R4.1 m and outer annulus 4.1–6.6 m, side by side at a common scale. Example moves outward from the disc and inward from the annulus, stopping short of the boss body. |
| Briar Regent | Front-paw swept capsule, radius 1.35 m, start 1.10 m ahead of the body and maximum 7 m travel. The rounded ends are real; obstacles can shorten the actual marked lane. Move across the lane, not farther down it. |
| Bengal Huntress | Primary fixed landing radius 2.30 m and second-phase counter radius 2.05 m, shared scale. Leave each separate landing mark; the diagram does not conflate the two commits. |
| Lunar Guardian | Full swept annular sector from actual start 2.35 m to limit 9 m, with a brighter exact starting band (wide .85 m or narrow .44 m). The gaps are exactly ±43° / ±34° (86° / 68° wide). The two sketches share scale and point into the committed opening, not through its lips; the later narrow wave moves faster. |

The dedicated geometry test measures the actual Great One collision box and real retained Oracle, Regent, Bengal and Lunar warning meshes; it compares real metre extents/caps/gap/start bands and runs actual boss collision helpers against example start/end points with the stock player radius. No new RNG, gameplay shape or timing is introduced. Visible render projection points (including arrows) must remain inside the measured diagram picture bounds.

The F5 test uses a real ordinary summoned and discovered boss (explicit progress-only checkpoint bypasses the long hunt, not the encounter/recorder), then declares four disposable in-memory preview SEEN stamps to inspect all five pages; no fictitious victories. It tests English and Russian, actual pause/menu/foliobook and Settings text-size toggle, 800×600 / 850×480 / 1280×720, both standard and large text. Every shown card, caption, arrow bounds, diagram, existing contents/index and viewport are measured. Encounter stamps stay unchanged while reading; the independent read-bookmark sidecar keeps its own behavior.

Run via `boss_movement_diagram_test` and Linux `tools/ci/test-boss-diagrams.sh`; both are part of `run_all_tests.sh`.
