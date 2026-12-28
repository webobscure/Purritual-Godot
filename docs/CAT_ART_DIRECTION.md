# PURRITUAL — Cat art direction / визуальное направление котов

**Feedback milestone / отзыв:** models currently look too cartoonish (27 Dec 2026). This visual pass sits alongside the 100-step gameplay/release roadmap; visual changes do not count as extra completed roadmap steps or change game rules.

## Target / Цель

- Dark ritual, semi-realistic adult feline anatomy. Stylized low-poly silhouettes remain readable from the actual gameplay camera; no need to imitate photographs or other games. / Мрачный ритуальный полуреализм: анатомия взрослого кота и читаемый силуэт, а не плюшевая игрушка. Низкополигональность остаётся художественным выбором.
- Less bulbous eyes, toy-like face and tubular legs; credible cheek/muzzle, ear folds, shoulders, hocks, paws and tapering tail. Individual breeds/species should still look recognizably different. / Убрать чрезмерно округлые глаза, игрушечную морду и цилиндрические лапы; показать щёки, настоящую морду, плечи, суставы и сужающийся хвост. Признаки пород и игровых видов остаются различимыми.
- Muted material colors and restrained ritual accents, motivated marks or collars; distinguish cats against dark ground through silhouette and value before tiny texture. / Приглушённая палитра и осмысленные ритуальные детали; на тёмной земле первыми читаются контур и светлота.

## Two parallel passes / Два параллельных направления

- Ordinary cats: first Normal/Fat/Black, then the remaining distinct types. Existing original rig/skin, all animations, body size, collision, paw support, carry sockets, movement/throw/receipt gameplay remain unchanged. Preserve opaque historical source attribution; original art modifications do not establish licensing for an underlying third-party asset.
- Bosses: first Scottish Fold (Great One) and Sphynx (Oracle), then review the other three; all five remain their established breeds and attacks. Preserve ground contact, actual animated attack directions, committed visible telegraphs, phase timing and clearance. Any replacement render geometry is tested against existing body/collision and animation contracts.

## Acceptance / Приёмка

1. Before/after studio and matched actual camera geometry, 850×480 first and 800×600/1280×720 checks. Same camera, poses, light, exposure and dark ground. Ordinary: standing, fleeing and carried; boss: idle and committed windup. Use real posed vertices; offline render is labelled, not a game GPU screenshot. / Сравнить одинаковую камеру, позы, свет и тёмный пол. Стоит, убегает и на руках; босс в покое и в предупреждении.
2. Body silhouettes, faceted fur/skin readability, paws grounded, eyes and head facing distinguishable, type recognition. Carry geometry stays inside real hand sockets. No aesthetic change may obscure a dangerous mark. / Контроль читаемости, опоры лап, направления взгляда, крепления в руках и видимости опасных меток.
3. Native EN/RU real F5 catches/carries/throws and boss phase/damage/warnings, exact existing rig/animation and no changed stats/RNG, pause/restart. Compare exact before/after, do not claim human difficulty/visual taste from headless checks alone. / Реальные игровые сценарии и неизменная механика; headless не заменяет живой визуальный плейтест.
4. First pilot comparisons go to the owner for taste feedback before propagating the style across every asset; continue technical work on independent features in parallel. / Первый пилот показываем владельцу до масштабного распространения стиля; независимые технические задачи продолжаются.

## Owner feedback and applied scope / Обратная связь и выполненный объём

The owner approved the matched Normal/Fat/Black studio direction on Dec 27 2026 (“это уже лучше”), followed by actual camera geometry comparisons. The same reversible anatomical morph and species-specific material direction were extended to all seven released ordinary cat types: Normal, Fat, Black, Orange, Golden, Ghost, Mushroom. Retained original rig and animation data, body size, collision, paw support and carrying mechanics; exact art gates use real native captures/carries/throws.

Владелец одобрил направление после студийного сравнения («это уже лучше»). Анатомия и приглушённые материалы распространены на все семь выпущенных видов. У Оранжевого сохранены полосы, у Золотого — металлический эффект, у Призрака — прозрачность, у Грибного — отдельная мантия.

Five bosses: Great One/Oracle original new anatomical surfaces on existing motion anchors; softer fur for Regent, more natural bronze rosettes for Bengal, restrained silver-gray pigment for Lunar. Matched actual F5 committed warning geometry/charge/camera unchanged, all associated collision/timing/rig contracts retained. Offline studio and geometric camera rendering, not GPU screenshots or a claim of manual playtest.

## Second art pass / Второй арт-проход — 27 Dec 2026 16:45 MSK

Owner feedback after playing build #80: bosses still look cartoonish; make **all cats more realistic**. The first-pass ordinary comparison was a partial positive response, not final visual approval of the ordinary roster or bosses. Build #82 is a functional candidate, not an accepted visual target.

После теста №80 владелец уточнил: боссы выглядят мультяшными; требуется более реалистичная анатомия **всех** котов. Первый положительный отзыв относился к сравнению обычных кошек, а не к окончательной приёмке внешности всех моделей. №82 — функциональный кандидат, не художественная приёмка.

- **Realism first / Реализм прежде декора:** continuous organic feline forms rather than disconnected spheres and tubes, believable shoulder/foreleg/hock and paws, actual feline muzzle/nose/whisker pads, inset almond eyes/eyelids, natural ears and tapering tail. Real body proportions and distinct breed traits, no plush/toy seams. Plausible fur direction, skin folds (Sphynx), subtle color variation. Dark ritual accents support the animal; they do not replace anatomy.
- **Three independent areas / Три направления:** all seven ordinary variants on preserved C2 rig and existing gameplay; Scottish Fold and Sphynx; Regent, Bengal and Lunar. Each new skin/texture must use original or existing documented source, preserve actual motion anchors, rig/clips, hitboxes, attack tells, carry contacts, health and RNG. New imported assets must be explicitly present in runtime sparse and packaged provenance allowlist.
- **Visual review / Визуальная приёмка:** actual model geometry in front/side/three-quarter perspective and in matched gameplay camera; pose comparisons standing/carrying and idle/attack/recovery. Neutral detail light and actual dark-ground camera; owner feedback before final style release. CPU/offline rendering labelled honestly, not a rendered screenshot claim. An improved near-field render alone does not establish readability during combat.
- **Performance / Производительность:** visual detailing should be measured and not overload existing CPU targets. Feral ground support optimization is staged separately with exact support/pose evidence and open budget thresholds; do not silently loosen targets or describe functional release as commercial/GPU-ready.

### Second-pass candidate / Кандидат второго прохода

The second pass is a **playtest candidate** for owner's visual feedback, not final photorealistic art or owner acceptance. Seven ordinary types use a reversible morph of the original C2 rig with adjusted torso/leg/head contours, directional coat/skin atlas and actual Head-attached whiskers; original carry and animation data preserved. Fold and Oracle are original continuous deforming surfaces on the established animated supports: low folded ears and groom for Fold, face/neck/skin wrinkles for Sphynx. Regent, Bengal and Lunar use original anatomically shaped joined-region surfaces with breed-specific markings and whiskers, anchored to existing pivots. Natural proportions improve readability before texture; at 850×480 many ordinary details remain too small to see during combat. Some secondary boss surfaces still intentionally read as stylized low-poly rather than a photographic animal; close views are supplementary to the actual camera. See individual source and proof notes. All new packed assets retain explicit provenance checks.

Второй проход — **кандидат для визуального плейтеста**, не окончательное художественное одобрение и не фотореализм. У семи обычных котов изменены пропорции туловища/лап/морды, шерсть и настоящие усы на исходной кости головы. У Великого и Оракула новые цельные деформируемые поверхности. Регент, Бенгал и Лунный получили анатомические формы и породные материалы на прежних опорах. Реальные атаки и перенос не менялись. В игровом масштабе мелкие детали по-прежнему требуют близкого взгляда; сравнения геометрии и отдельные программные рендеры не являются нативной GPU-приёмкой на Mac или Windows. Внешность предстоит оценить владельцу на новом тестовом билде.

Owner's next feedback, 27 Dec 17:15 MSK: bosses should be visually darker, with the natural anatomy kept. Dark ritual palette is a new presentation refinement; preserve boss-only value contrast and exact warning surfaces. / Следующий отзыв владельца: боссы должны выглядеть мрачнее, сохраняя новую анатомию. Изменяем именно художественный тон, не геймплей и не видимость предупреждений.

The darker visual pass is now authored separately from the naturalistic geometry: smoked charcoal Fold, muted ash/plum Sphynx, silver-soot Regent, copper-soot Bengal and silver slate Lunar. Only the documented pigment channels and the five existing boss-only lights changed; no new warning lights, hitboxes, anchors, movement, or attack timing. Actual native Godot Compatibility software comparisons measured all five against their dark floor and committed warning surfaces. See [Dark boss pigments](DARK_BOSS_PIGMENT.md). Final visual approval remains with the owner after playing the new candidate.
