# Roadmap 087 — exact static scenery batching

The WorldBuilder already submits zone decoration by kind/chunk MultiMeshes.
This pass targets the remaining authored clearing's **identical**
noninteractive static primitives under the explicit Arena Ground, Trees
and Props roots, after the unchanged _build_* routines. No world plan,
seed, random placement, geometry dimension, material, collision/AI, path,
landmark, visibility setting or combat value is regenerated.

A batch is allowed only for direct, visible, script/group/child/owner-free
MeshInstance3D with the same exact shared PrimitiveMesh and opaque
StandardMaterial3D override, same render layers/cast/GI flags, same
14-metre spatial chunk, and no special surface override, skin, transparency,
occlusion/custom bounds/LOD, visibility range or sorting flags. Shader
see-through trees, unique random meshes, nested/interactive objects, lights,
particles and any unsupported authored state remain individual; no
normalization of near-identical meshes. The submitted local transforms are
exactly the previous MeshInstance transforms. MultiMesh's explicit bounds
are the union of each transformed original mesh AABB.

Parent visibility is the original root, not an independent overlay. The
boundary ring/landmarks are not density-reduced micro scenery. In the
graphics integration, **presence and boolean value** of
graphics_micro_low_keep are part of the batch key and copied to the
result, so a kept micro instance, dropped micro instance and untagged
critical object can never share a density-controlled batch. Run compaction
after _build_small_props, before applying the quality visibility.

Headless MultiMesh transform readback can return identity; retain the
small bounded immutable list of exact submitted transforms as CPU metadata
on each batch. This is also the authoritative render geometry for existing
Feral visual paw support. The real Feral and its two preview observers
enumerate old individual mesh records **and** grouped submitted records,
retaining their original cylinder/cone filtering and support heights. The
existing Marsh journey's floor-height check similarly measures all actual
represented cylinders, not just survivors of batching.

## Verification

- tests/static_decor_batch_test.tscn: exact resource/material/local
  transform matching, spatial chunk partition, culling AABB, 089 graphics
  tagged/keep boolean partitions, unchanged special/ineligible/shader/
  translucent/light/physical/nested nodes, idempotency and parent visibility.
- tools/ci/test-static-decor-batches.sh: ordinary configured F5 seeds
  42 EN / 83 RU and independent disposable profiles. Rebuild the unchanged
  authoring functions off-tree from the same deterministic clearing stream,
  compare every represented mesh/resource/transform/render flag (not a
  rounded hash or count alone), actual clearing RNG state and live run
  streams/World obstacle count. Count actual render node reduction and
  instance submissions, assert culling bounds; actual ordinary Feral
  support probes all 64 original rim patches; existing prop toggle hides and
  restores Props/Trees while the Ground boundary remains visible.
- Existing World render-object bound and actual Marsh warning/damage
  lifecycle remain unchanged regression gates. Headless claims only exact
  static geometry and real instance/node counts, not GPU draw calls, FPS
  or a rendered screenshot.

Measured standalone with 085 merged, before 089 optional density settings:
EN seed42 Arena 337 original primitive nodes → 277 render nodes, 60 fewer,
64 exact submitted instances in four local batches. RU seed83 323 → 261,
62 fewer, 68 represented instances in six batches. Largest local batch 17
instances. All original primitive records and floor probe values exactly
matched. The existing overall World test reports 223 WorldBuilder decor
MultiMeshes and 378 remaining separate scene meshes under its unchanged
420 threshold. These are actual scene node/instance counts, not a measured
GPU FPS/draw-call claim.
