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
