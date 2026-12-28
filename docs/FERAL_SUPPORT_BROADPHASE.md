# Следующая оптимизация / Feral paw support broadphase

Отдельна от замороженного функционального RC и отчёта 090. Единственное
изменение runtime — `scripts/enemy/feral_view.gd`, поиск **визуальной**
опоры лап уже существующей модели. Не изменены геометрия, коллизии,
движение/камера, анимационные данные/решатель ног, состояния, атаки,
здоровье, RNG или число врагов.

Прежний код на каждом запросе перебирал все 95 цилиндров `Arena/Ground`.
Вместо этого при считывании той же геометрии сохраняется полный прежний
список и строится сетка 4 м: каждая опора лежит во всех ячейках своей
консервативной AABB (прежний радиус + 0,10 м + числовой запас 0,001 м).
Внутри ячейки **тот же точный** круговой тест `Vector2.length()`, тот же
`maxf` и исходный порядок опор. Прежний максимум начинается с нуля,
поэтому конечная высота ≤0 не способна поднять опору и не индексируется.
Неконечные или чрезмерно большие геометрия/координаты используют прежний
полный список вместо приближения. Кэш принадлежит только фактической
арене текущей сцены; при R/смене карты перечитывается, не удерживает арены
через сильную ссылку. Никаких новых узлов или действий в симуляции.

Воспроизводимый тест: Linux Godot 4.7.2, disposable профиль, **real-time**
headless (`--max-fps 60`, не `--fixed-fps`), один настоящий F5 seed2026 и
три физических R на тот же seed. 100 живых Feral, контролируемая старая
нагрузочная фикстура с неподвижным защищённым игроком. В чередовании ABBA
сравнивается производственный `FeralView._support_floor_at` с независимым
точным старым полным перебором реальных `StaticDecor.records`. До замера
проверяем плотную сетку, центры, границы окружностей, границы ячеек,
дальние координаты и действительные запросы опоры уже прогретых ригов;
после замера — положения всех 400 реальных лап. 120 physics ticks прогрева,
12 ticks свидетельства (время не учитывается), 300 ticks измерения без
дополнительной инструментации, ровно 100 живых акторов. Имеющийся таймер
позы — wall time, независимый Linux CPU clock — actual process CPU всех
потоков. Дополнительно настоящий R на отличный seed83, где старая и новая
геометрия действительно различаются; все точки новой опоры должны точно
совпасть с новой реальной геометрией, а не с кэшем старой сцены.

```bash
GODOT=/path/to/godot PERF_LOG_DIR=/path/to/logs \
  bash tools/ci/profile-feral-support.sh
```

Criterion declared before profiling: exact geometry/posed paw requests and
real actor counts, equal microbenchmark sums and >2× isolated probe CPU
speedup, ≥10% median native OS process CPU/tick improvement across ABBA
with both candidate windows within or below baseline range, consistent
pose wall reduction. This is diagnostic performance evidence, **not** a
GPU benchmark, promised FPS or changed/replaced target. The original 8ms
mean physics gate and 090 16.667ms conservative CPU p95 target remain
unchanged and must not be reported passing unless actually measured.

## English summary

Scene-local conservative AABB buckets only for finite positive raised
visual support disks. Full-list fallback preserves exact original
semantics for exceptional queries or geometry; exact circle and max
remain authoritative. Native same-input ABBA profile, independent original
full-list observer, exact real paw support, distinct terrain restart and
unchanged previous tests. Separate next-release optimization, not part of
measured frozen 090 RC source. No native GPU/FPS claims.

## Actual next-release runtime results / измерения

Точный базовый runtime `20e3050d9d668f8bd36664fb034ba1a35c4c21190dad3431c6226ed1a1bd4b5a`, кандидат `1cd43d0f6d8b86f26a173b2ddf94e226ff133b5d51245b652ccdf7753d1645f3` (оба SHA-256 манифеста production). Различие только в `feral_view.gd`; проверено до и после реального профиля. **30/30** проверок, чистый console, exit0. Все 29 024 плотных точки и границы (14 462 реально приподнятых) совпали точно. Каждая из четырёх нагрузок: 6 887 реальных запросов уже прогретого рига совпали точно, 400 фактических положений лап совпали точно, 100 живых Feral и ровно 30 000 вызовов pose за окно. Настоящий R seed83: из 12 769 точек 3 027 отличаются от старого поля опоры, но **все** совпадают с новым точным старым алгоритмом на новой геометрии.

| Microprobe | CPU, ms | Wall, μs | Calls | Exact sum |
| --- | ---: | ---: | ---: | ---: |
| original | 680.0 | 680019 | 33176 | 715.280013203621 |
| candidate | 80.0 | 79275 | 33176 | 715.280013203621 |
| candidate | 90.0 | 88476 | 33176 | 715.280013203621 |
| original | 850.0 | 813645 | 33176 | 715.280013203621 |

Медиана CPU 765→85 мс, **9×** при точно одинаковых суммах.

| Actual native ABBA | OS CPU/physics tick, ms | Existing pose wall/tick, ms | Engine physics mean, ms | Conservative p95 sum, ms | Alive |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| original | 40.77 | 21.98 | 197.68 | 757.79 | 100 |
| candidate | 30.03 | 14.86 | 75.67 | 237.25 | 100 |
| candidate | 28.30 | 14.84 | 98.51 | 228.07 | 100 |
| original | 41.80 | 23.93 | 149.37 | 473.22 | 100 |

Результат по заранее выбранному критерию: native OS process CPU mean/tick 41,28→29,17 мс (**−29,35%**); оба кандидата быстрее обоих исходных повторов. Имеющийся суммарный pose wall/tick 22,95→14,85 мс (**−35,3%**). Это измерение полного процесса и отдельно wall timer позы в конкретном облачном headless fixture, не время GPU и не обещание FPS. Цели по CPU p95 16,667 мс и прежнему physics mean 8 мс **не достигнуты** (например, кандидаты physics mean 75,67/98,51 мс), не ослаблены и остаются открытыми. Ранее измеренный отчёт 090 замороженного RC не переименован в результат этой оптимизации.

## Existing Feral, World and restart gates / прежние проверки

WORLD 25/25, static decor 087 unit 7/7 + ordinary F5 EN42 10/10 + RU83 11/11, expanded pilgrimage 49/49, Feral animation 40/40, readability 97/97, focused Hit 110/110, run recovery 98/98, upper hit impulse 160/160, production Shadow-as-Feral 36/36, resource lifetime 094 6/6 and actual distinct-map restart 40/40. Existing thresholds unchanged. The actual old 087 observer still verifies all 64 raised boundary patches, and 094 covers 10 different actual map generations with zero orphans.

An inherited **test fixture** failure was reproduced identically before any correction on both exact runtime baseline and candidate: old dev combat `World.obstacles_near(Vector3(-15,0,7),8)` did not pick a valid obstacle, printed `(0,0,0)` and `gap 7.3788m`, 33 checks/1 failure, exit1. The test-only correction selects an actually registered solid nearest to the old intended region, finds both free endpoints at the original radius+0.8 offset, and explicitly asserts the direct body path is blocked. Original actual travel >1 m and minimum clearance ≥−0.02 m assertions are unchanged. Re-ran the entire corrected dev combat test against **both** exact before/after runtimes: 34/34 each, both select the same real registered obstacle `(-18.90088,-1.585979,0.337094)` from 630 actual solids, both genuinely detour with min clearance 0.0001 m. No gameplay or runtime pathfinding modification. Old developers' review-output directories were absent from the sparse snapshot; created the empty directories only in the disposable test copy (negative log preserved), then moved generated review evidence out of runtime so both complete manifests still match exactly.

Total distinct candidate gates above (including corrected dev combat) **723/723**, plus production ABBA and different arena **30/30**, no remaining gate failure with corrected fixture. The old 8ms CPU budget and 090 CPU p95 target are still OPEN; no GPU or native FPS claim.
