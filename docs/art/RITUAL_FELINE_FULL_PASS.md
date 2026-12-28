# Full ordinary feline direction / Единый облик обычных котов

Historical first seven-type pass: the later adult naturalistic anatomy/whisker/coat refinement is in [RITUAL_FELINE_NATURAL_PASS.md](RITUAL_FELINE_NATURAL_PASS.md).

The owner approved the Normal/Fat/Black studio pilot (“это уже лучше”). The same reversible anatomical morph is now enabled for **all seven released ordinary cats**, without another GLB modification or any gameplay/rig change. The original C2 appearance and per-species palettes remain available at zero target weight; unreleased catalogue fixtures keep their original art by default.

| Released type | Grounded variant and retained identity / Вид |
| --- | --- |
| Normal | Ash calico, adult head and eyes; original irregular coat pattern. |
| Fat | Smoky lilac, recognizably broad original Fat morph and heavy 1.32×0.94×1.2 scale. |
| Black | Graphite base, smoky patches, established high-readable muzzle/rim and glowing eyes. |
| Orange | Muted natural ginger/cinnamon, the same actual UV-baked forehead/flank tabby bars, green iris and existing burst/rest/Speed Surge. |
| Golden | Burnished warm copper-gold, still metallic; original sparkle, trail and actual Golden Boon. |
| Ghost | Grounded body silhouette with cold soft markings; **exact** existing alpha center/edge, per-cat material, hover, no-shadow, emissive eyes, phase/catch behavior retained. |
| Mushroom | Mature moss-dark coat; same real separate bone-mounted two-part fungal mantle, color and medicinal eye, original native habitat and Spore Mend. |

Новая форма морды, глаз и ушей одинакова по художественному направлению, но признаки видов сохранены. Ничего не меняется в физике, скорости, HP, энергии, выпадении пород, RNG, анимациях, объёмах захвата, креплении в руках или механике жертвоприношения. У призрачного кота сохранена прозрачность и реальные фазы; у грибного кота осталась отдельная модель шляпок; у рыжего осталась исходная полосатая UV-маска.

The pilot had already appended the one zero-default art target to the original GLB. The expansion changes **only** the explicit per-species style/material table and intentional expectations for new Orange/Golden colors, keeping strict UV/mask and original baseline comparisons. The original binary/accessors/47-bone rig/nine clips/Fat morph remain pinned by `tools/ci/check-feline-source.py`. Seven genuine actual E catch/side-carry/throw journeys, native camera projected geometry and unchanged actor properties are tested in both locales. The old C2 rig, natural Orange/Mushroom births and effects, and living cradle regressions remain active. No added HUD, input or new translation keys. Attribution was not resolved by our local derivative morph. Step 099 now credits the corroborated original author in the game and documents the missing original license HTML as a remaining provenance concern (see [Credits and distribution audit](../CREDITS_LICENSE_AUDIT.md)).

The native proof uses real Godot F5 posed world-to-screen vertices and the original skeleton/camera/socket values. `tools/render_feline_native_projection.py CAPTURE ASSET_DIR OUT --species orange_cat,golden_cat,ghost_cat,mushroom_cat --detail-review` renders both exact 850×480 projected geometry and a separate enlarged detail view with approximate matched lighting. It includes the original true Orange UV mask, spectral alpha approximation and actual unindexed fungus triangles; it is **not** a Godot GPU screenshot. Every real Mushroom pose checks both unchanged bone-mounted accessory meshes. A local Compatibility/llvmpipe graphical experiment reached the actual configured scene and guide, but cloud software rendering did not complete the framebuffer capture within a reasonable time, so it is not included as a successful test or shipped source. Native Forward+ rendering remains for real platform review.
