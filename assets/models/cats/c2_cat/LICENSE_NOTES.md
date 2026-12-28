# License notes — source cat model

| Field | Value | Status |
|---|---|---|
| Asset | "Rigged and animated Cat", Blend Swap #86110 | from `86110 - LICENSE.html` inside `~/Downloads/Rigged and animated Cat.zip` |
| Source URL | http://www.blendswap.com/blends/view/86110 | stated in the license file; **the page returned HTTP 404 on 2026-10-15** (also `/blend/86110`), so it could not be read |
| License | Creative Commons Attribution 3.0 (https://creativecommons.org/licenses/by/3.0/) | stated in the license file |
| Upload | 2016-09-28 00:49:13, Blender 2.77, Cycles | license file |
| Author | **not verified on Blend Swap.** Strong corroboration for **Jonas Dichelle** (YouTube channel *JonasDichelle*) | see below |
| Original file | `cat.blend`, 27 746 776 B, SHA-256 `fda4b80f1a06e67a1cc04396b858085faa5cd9742f28d9bde9837aaeab2727fa` | unchanged before/after this work |

## Evidence for the author

1. The license file's description, written by the uploader: *Fully Rigged and Animated cat with dynamic Hair. From my Film "Skater Cat": https://www.youtube.com/watch?v=dsc3bmn9UdI* — the uploader claims the film as their own.
2. YouTube oEmbed for that video (fetched 2026-10-15): title "Skater Cat - 3D animation", `author_name` **JonasDichelle**, `author_url` https://www.youtube.com/@JonasDichelle.
3. Packed image paths in the .blend begin `//Jonas Dichelle/web/Projects/...` — consistent, but **a file path is not proof of authorship** and is not used as such.

Items 1+2 tie the uploader to the channel only through the uploader's own claim. The Blend Swap uploader username was not seen. Before any distribution: confirm on the Blend Swap page (or contact the author).

## Required attribution (CC BY 3.0) — proposed wording, not yet used anywhere

> Cat model based on "Rigged and animated Cat" by Jonas Dichelle (Blend Swap #86110), licensed under CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/). Modified: re-rigged for export, re-proportioned, restyled, Fat shape added.

CC BY 3.0 also requires indicating that changes were made and not implying endorsement.

## Modifications performed (D5-M Stage A + D5-M2), all in isolated copies

- Stage A: constraint rig evaluated to its fixed point and baked onto a clean 74-bone deform rig (no IK/constraints); B-bones flattened; weights limited to 8 per vertex; walk/run re-keyed at 24 FPS, run loop closed; hair, background, camera, empty `eye` object and HDR images not exported; calico texture reduced to a 500x500 zone mask.
- D5-M2: body subdivided once; per-variant proportion edits (head, legs, paws, torso, cheeks, ears, tail, eye size); IK-controller weights moved to the FK paw; weights > 1 clamped; new "fat" shape key; eye "EyePlane" UV layer; new stylized materials (Godot shaders).

Nothing was published or distributed. License information was not removed from any file.

## D5-M2.1 additions (2026-10-15)

No change to the license facts above: the Blend Swap page was not re-checked as verified; the author remains **not fully verified**; no attribution has been used anywhere; nothing was published.

Modifications performed in D5-M2.1 (isolated copies only): C1/C2 proportion edits (head, legs, paws, compact body, chest, cheeks, ears, eye sockets), skin-weight smoothing in measured hot spots, root-motion translations scaled by the leg ratio, "Zones" vertex colour layer, coat mask with dilated UV islands, Fat morph with chest.

## D5-M3A additions (2026-10-15)

License facts unchanged; author **still not fully verified** (Blend Swap #86110 page returned 404 in D5-M2; not re-attempted as verification would need the original page or the author). Nothing was published or distributed; no attribution text has been placed anywhere.

Modifications performed in D5-M3A (isolated copies only): weight hygiene (outlier weights removed), walk/run de-twist of limb bones, run hind-body lowering, root-motion retarget kept from D5-M2.1, seven new clips authored on the clean rig (idle, alert, tired, carried, thrown, captured, flee), OPTIMIZED body decimated with joint protection and eyes decimated.

**Remaining attribution work before any commercial release:** confirm the uploader on Blend Swap (or contact Jonas Dichelle via the YouTube channel tied to the "Skater Cat" film named in the license file); agree the credit text (draft above) and where it appears (credits screen / about); keep `86110 - LICENSE.html` with the shipped source assets; state that the asset was modified.

## D5-M3A.1 additions (2026-10-15)

License facts unchanged; author still **not fully verified**. Nothing published. Modifications in this stage (isolated copies): shoulder joint re-driven along a baked scapula trajectory, bone reduction to 47 (Rig A) / 42 (Rig B) with weights merged into the nearest kept ancestor, static animation channels snapped to rest.

## D5-M3B — integrated into PURRITUAL (2026-10-15)

License facts unchanged; the author is still **not fully verified**. No author information
was added. The credit text above is still a proposal and is not shown anywhere in the game.

What ships in this repository: `export/c2_cat.glb` (Rig A, exported from the D5-M3A.1 work
file, unmodified) and `export/c2_coat_mask.png` (the zone mask, derived from the source's
calico texture). The Blender source and the original `cat.blend` are not in the repository.

**Release blocker** (not an integration blocker): before any distribution, confirm the
uploader of Blend Swap #86110, agree and place the CC BY 3.0 credit with the modification
notice, and keep `86110 - LICENSE.html` with the source assets.

## 099 — source corroboration and live credit (2026-12-27)

The earlier entries describe the October verification state. The current [Blend Swap listing #18519](https://blendswap.com/blend/18519) has the exact title “Rigged and animated Cat”, uploader **JonasDichelle**, and exact Skater Cat film/video ID `dsc3bmn9UdI` recorded above. The independent [2018 published article](https://skrolli.fi/content/uploads/2018/12/Pelimoottori_harrastusprojektina_Skrolli20184.html) identifies old #86110, Jonas Dichelle and CC BY 3.0. The same source title, old URL, current corroborating URL, Jonas Dichelle (JonasDichelle), CC BY 3.0 deed, modification and non-endorsement notice are now available in the offline in-game Settings → Credits. Subsequent modifications include Orange tabby art and seven-type grounded anatomy/face material work. No new source ZIP or author contact occurred.

This addresses the historical absent-credit issue with strong corroboration. The actual original `86110 - LICENSE.html` and source ZIP remain absent from the inspected cloud copy. Preserve the genuine original in the source-asset records before commercial distribution; this note and UI are not a substitute for that evidence or a guarantee of legal clearance. See [Credits and distribution audit](../../../../docs/CREDITS_LICENSE_AUDIT.md).

## Breed epilogues
The epilogue uses this same shipped C2 rig and its ordinary animation clips.
Original additional work consists of per-breed post-clip ear/head/tail shapes
and gestures, and procedural Bengal and Sphynx pigment baked against the rig’s
UVs. No new external source or modified copy of the GLB is distributed.
The existing source/author, CC BY 3.0 and modification notices remain available
offline in Settings → Credits.
