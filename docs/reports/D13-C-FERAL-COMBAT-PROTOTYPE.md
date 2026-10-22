# D13-C — боевой development-прототип Feral

Зафиксирован кандидат **D13-C-51dd49298d2a8b7d**: [манифест с SHA-256 и копиями 14 файлов исходников](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/candidate_manifest.json>), копии в `assets/models/feral_combat/candidate_sources/`. Одобренные пользователем B Hit и исправленный Hit → Run сохранены. Реализован изолированный боевой прототип; интеграции в основную игру нет. Итоговый фокусный набор: **33 проверки / 0 провалов**. Единственный полный последовательный прогон — **52 набора / 2069 проверок / 0 провалов**, включая smoke основной сцены без ошибок/предупреждений. Повторов полного прогона нет. Визуальное ревью непрерывного боя остаётся пользователю.

## Запуск и материалы

Из корня PURRITUAL:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path . --scene res://scenes/dev/feral_combat_preview.tscn -- --count=1
```

Для шести — `--count=6`. WASD/стрелки — движение; Space/ЛКМ — штатная атака; Shift — рывок; **M — переключить существующую автоатаку игрока**; 1/6 — пересоздать группу; R — полный перезапуск; Esc — штатное меню паузы. После смерти игрока — R или перезапуск через меню. В обычном ручном запуске исходная автоатака RUN включена.

[Страница четырёх записей](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/index.html>) · [Dev-сцена](</Users/atfamily/Game Development/Purritual/scenes/dev/feral_combat_preview.tscn>)

| Сценарий | Native 800×600 | Native 1280×720 |
|---|---|---|
| Один Feral | [Видео](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/capture_1_feral_800x600_clean.mp4>) | [Видео](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/capture_1_feral_1280x720_clean.mp4>) |
| Шесть Feral | [Видео](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/capture_6_feral_800x600_clean.mp4>) | [Видео](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/capture_6_feral_1280x720_clean.mp4>) |

Четыре MP4: 60 fps, нормальная скорость, без масштабирующего фильтра, монтажа внутри боя, надписей состояний и маркеров. Звук не включён. Штатные вспышка/виньетка урона игрока, hit-stop и death puff сохранены; новых маскирующих эффектов Feral нет. Godot MovieWriter использует fixed-fps 60: это запись реальной симуляции с её штатным замедлением HitStop, а не измерение скорости рендера. Все четыре файла полностью декодированы, metadata/native-размеры/хеши проверены. Скрипты адаптера одинаковы во всех четырёх записях. [Манифест](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/capture_manifest.json>), [валидация медиа](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/media_validation.json>).

Записи используют **повторяемый ввод кнопок штатному игроку в режиме ручной атаки** (`--review-input`): смена направления/силы движения, остановки, короткий подход для наведения, затем Space с 4,4 с игрового времени через 0,70 с. Первый противник получает возможность атаковать до ответа игрока. Ни координаты игрока после начального размещения, ни траектории/клипы врагов, ни их попадания этим режимом не задаются. Вся погоня, выбор момента атаки, дистанции, столкновения, урон и смерть рассчитываются существующими контроллерами. Это ввод через Input, а не запись игры человеком. Без `--review-input` сцена полностью управляется пользователем.

[Контрольный дубль со штатной автоатакой](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/history/automatic_attack_control/capture_1_feral_800x600_clean.mp4>), где один Shadow погибает до первого выпущенного удара, сохранён в `assets/models/feral_combat/history/automatic_attack_control/`. Промежуточные дубли и вариант до исправления контактов тоже сохранены в `history/`; их нельзя считать итоговым кандидатом.

## Что подключено

- [Harness](</Users/atfamily/Game Development/Purritual/scripts/dev/feral_combat_preview.gd>) переносит неизменённые узлы WorldEnvironment, Lighting, World, Arena, RitualPit, CameraRig и Effects из исходной сцены до входа её корня в дерево. Основной LevelFlow, волны, кошки, босс, XP/upgrade UI здесь не запускаются. Используются исходные Player.tscn, EnemySpawner и Enemy.tscn, тот же seed 2026, существующие препятствия и реальная follow-камера. FOV/освещение/Ash не перенастраиваются.
- [Типизированный dev-адаптер EnemyView](</Users/atfamily/Game Development/Purritual/scripts/dev/feral_combat_adapter.gd>) заменяет только визуальный child конкретных экземпляров в этой сцене. Enemy.gd, EnemyRegistry, main scene и player script не редактируются. Обычный Enemy вне сцены создаёт прежний EnemyView.
- [Отдельный семплер позы](</Users/atfamily/Game Development/Purritual/scripts/dev/feral_combat_pose.gd>) наследует сохранённый B. `move_actor=false`: никакого независимого root travel, телепортации или обхода коллизий. Скорость берётся из `CharacterBody3D.get_position_delta()` после `move_and_slide`, направление — из фактического движения; при атаке — из зафиксированного `aim_dir`. Мировые опоры решаются поверх фактической позиции тела. Недостижимые опоры освобождаются, тело к ним не подтягивается.
- Idle — фактический покой; Walk — фактическая малая скорость 0,025–0,6 м/с; Run — выше. Исходные ключи Run не изменены. Частота выборки соответствует пройденной дистанции: штатные 3,5 м/с требуют примерно 2,51× скорости воспроизведения исходного цикла, рассчитанного на 1,395 м/с. Исправленный поиск фазы/переход опор унаследованы; предварительный разгон art-preview заменён фактическим перемещением игрового тела. Это отдельная адаптация, контроль не переписывается.
- Attack следует реальным WINDUP/RECOVER. Штатный windup 320 мс отображается на anticipation + strike Ash; визуальная выборка 0,50 с приходится на настоящий `_release`, затем существующий recovery 260 мс отображается на оставшуюся часть клипа. Клип ничего не вызывает в damage/AI и не продлевает игровые состояния.
- В Shadow нет игрового Hit-state: обычный урон добавляет knockback и **не отменяет melee WINDUP**. При попадании в Run включается B Hit и его исправленное восстановление. При попадании во время Attack тот же импульс накладывается на реальную продолжающуюся атаку. Базовая отдача применяется перед IK, сохраняющий ноги верхний слой B — после IK. Близкие попадания внутри активных 0,6 с объединяются в текущую визуальную реакцию без сброса позы или отложенного фиктивного удара; каждое всё равно наносит штатный урон и knockback.
- Death терминален немедленно. Штатное тело отключает коллизии/урон, выдаёт награду один раз и удаляется через прежние 0,42 с. Только визуальный child сохраняется отдельно, чтобы закончить неизменённый клип Death 2,2 с, затем удаляется. Повторный Hit/Run после смерти не оживляет его. Смерть игрока штатно останавливает enemies; presentation возвращается в Idle, не зависая в Attack.

## Проверки и воспроизводимые дефекты

[Тест](</Users/atfamily/Game Development/Purritual/tests/feral_combat_test.gd>), [итоговый фокусный журнал](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/focused_final.log>), [данные контактов/событий](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/contact_events.json>).

Фокусный итог — **33 / 0**: парные 720 тиков / шесть врагов дают точное совпадение позиций тел, HP, состояний, таймеров и strike counts с прежним EnemyView; реальные атака/попадание/промах; направление визуального strike; независимость урона и cooldown; Hit в Run/Attack; интервалы повторного урона 2/6/12/42 тика; смерть именно из Run/Attack/Hit; терминальность и прежний срок удаления тела; шесть преследующих тел; CPU-скин подошв; настоящее slow → Walk; смерть игрока; обход существующего препятствия; отсутствие замены production EnemyView. Для парной детерминированной проверки одинаково отключены HitStop и звук в обеих ветках; причина — уже документированная зависимость time_scale от группировки кадров. Обычный preview и видео сохраняют HitStop и стандартную аудиологику.

В контактной выборке: минимальный зазор CPU-деформированной подошвы **+2,409 мм**, максимальная ошибка сохранённой опоры **0,117 мм**, устаревших опор после начала swing — **0**, независимое смещение visual anchor — **0**. Измерение дискретное, не непрерывная гарантия отсутствия любых пересечений. У существующего препятствия `(-22.75103, 6.084784, radius .264174)` минимальный зазор игрового тела ~0,8 мм; обход выполняет исходный World.steer/CharacterBody, а не анимация.

Все неудачные попытки сохранены, пороги не ослаблялись:

| Наблюдение | Условия / результат | Исправление |
|---|---|---|
| Ошибки типизации нового теста | `focused_attempt_01.log`, скрипт не загрузился; запуск остановлен | Явные типы WeakRef/String; это не результат боевой проверки |
| Несовпадение парного старта | `focused_attempt_02.log`: 25 / 1; `paired_diagnosis.log`: первое отличие уже на tick 0, разница одного physics tick | Фикстура синхронизирует старт после регистрации физики; следующий запуск 25 / 0, точное сравнение сохранено |
| Ложный сигнал −161 мм | `focused_attempt_04.log`, `sole_diagnosis_01.log`: вершина травяного конуса ошибочно считалась полом | Dev-проба принимает только плоские цилиндры Ground; модель/арена не меняются |
| Реальные −35 мм у границы пятна | `sole_diagnosis_02.log`, test tick 288 / Attack | Проба опоры учитывает footprint лапы 10 см, а не только костный pivot; повтор `_03` проходит |
| Отдача после IK при Hit внутри Attack | `history/before_attack_hit_contact_fix/focused_final.log`: 33 / 2; test tick 360, подошва −11,1 мм, ошибка опоры до 84,7 мм. Архивный six/800 ролик, участок примерно 5,4–6,3 с | Только dev-порядок: базовая отдача → контакты → B; `attack_hit_contact_recheck.log` и итоговый 33 / 0 проходят |

Время test tick указано как диагностический тик теста, а не как точный таймкод видео. Первая версия с ошибкой контактов и её видео/замеры/код сохранены в `history/before_attack_hit_contact_fix/`; итоговые ссылки выше ведут на исправленный вариант. [Архивный six/800 до исправления](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/history/before_attack_hit_contact_fix/capture_6_feral_800x600_clean.mp4>). [Все результаты фокусных и диагностических запусков](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/test_history.json>) сохранены; полный прогон не повторяется ради PASS.

Полная регрессия: **52 набора / 2069 проверок / 0 провалов**, ровно один последовательный запуск после завершения захватов, ffmpeg, замеров и проверки медиа. UTC 2026-10-20T18:32:25.989854+00:00 → 2026-10-20T19:03:01.753617+00:00, 1835.727 с, exit 0. ENEMY LOAD: 100 обычных Shadow Creatures — 5,05 мс, p95 5,49 мс, порог 8 мс; этот результат не является замером Feral. MAIN SCENE: 4000 кадров, 0 ошибок/предупреждений. [Лог](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/regression/full_sequential.log>). [Результат/метаданные](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/regression/result.json>). Предстартовый список процессов пуст; 123 успешных выборочных снимков, максимум 1 Godot одновременно, захватов/ffmpeg не найдено. [Аудит процессов](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/regression/process_audit.json>). Старые пять Feral-наборов сохранены, новый набор зарегистрирован одной строкой в runner.

## Производительность — отдельные оконные запуски

Godot 4.7.2 stable, Apple M4, Metal 4.0 Forward+, MSAA из проекта, native viewport, VSync выключен, ограничение 60 fps; четыре последовательных запуска, **без MovieWriter/кодирования/параллельных тестов**. По 8 с игрового времени, первые 2 с исключены; 371 кадр для одного и 374 для шести. Режим измерения сохраняет всех Feral живыми: существующая автоатака игрока выключена, Space не подаётся; NPC действительно преследуют/атакуют маневрирующего игрока. HP, урон и AI не изменяются. В каждой выборке живы соответственно 1 или 6. Это измерение погони и атак Feral при постоянной живой популяции. Hit B, поиск фазы после Hit и массовая смерть в этих замерах отдельно не профилировались; их пиковая стоимость остаётся ограничением этих данных. Средняя стоимость произвольного боя не установлена.

| Native / враги | Средний интервал кадров, мс | p95 интервала, мс | Physics mean, мс | CPU pose/IK за кадр, мс | Render CPU mean, мс* |
|---|---:|---:|---:|---:|---:|
| 800×600 / 1 | 16,665 | 18,061 | 0,884 | 0,151 | 1,218 |
| 800×600 / 6 | 16,666 | 17,219 | 1,507 | 0,518 | 0,888 |
| 1280×720 / 1 | 16,663 | 17,624 | 1,054 | 0,153 | 1,167 |
| 1280×720 / 6 | 16,666 | 18,123 | 1,577 | 0,497 | 0,879 |

\* Render CPU — сумма измеренного viewport render CPU и frame setup CPU, вся сцена. CPU семплера — накопленная разница `Time.get_ticks_usec()` вокруг dev-pose/IK вызовов между render frames, включая все вызовы физики; он уже входит в physics, складывать эти столбцы нельзя. Это не отдельный таймер GPU skinning. Данные всей сцены зависят также от камеры, мира, VFX и состояний NPC; меньший render CPU шести не доказывает отрицательную стоимость Feral. Нулевой сцены для вычисления чистой добавочной стоимости нет.

GPU timestamp API во всех четырёх запусках вернул 0 несмотря на включённое измерение; **время GPU недоступно**, его нельзя назвать нулевой стоимостью. CPU monitor TIME_PROCESS также сохранён сырым, с заметной межзапусковой вариативностью; это не изолированный таймер Feral и не основание делать вывод о максимальном FPS. Лимит 60 fps ограничивает выводы о запасе производительности. [Сырые запуски/условия](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/benchmark_manifest.json>), [mean/median/p95 всех доступных метрик](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/review/benchmark_summary.json>).

[Проверка GLB](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/geometry_audit.json>) подтверждает базовый экспорт Ash: **13 910 triangles, 27 bones, 4 material slots** на Feral; шесть экземпляров — 83 460 triangles базовой геометрии и 162 кости. Материалы и импортированные meshes общие; позы/AnimationPlayer индивидуальные. Сохраняются унаследованные culling bounds и стандартные импортные LOD, поэтому реальное число примитивов в кадре отличается от полного экспорта; monitor primitives включает мир и дополнительные проходы. Уже существующий crowd GLB 7040 triangles не внедрялся. Нагрузок 30–60 Feral в этом проходе нет, линейной экстраполяции или заявления production performance нет. ENEMY LOAD измеряет прежних production enemies и не заменяет эти замеры.

## Покадровый вывод и ограничения для ревью

Доступная проверка — **только выбранные кадры** всех четырёх роликов при native-размерах; непрерывный просмотр 1× не выполнялся и не имитируется. В этих кадрах не найден нового грубого разрыва головы/шеи/плеча или явной крупной потери связи лап с телом. Это не подтверждение плавности, веса, отсутствия скольжения между кадрами или узнаваемости боя на 1×.

- Six/800 и six/720, **4,60–6,30 с**: существа окружают игрока, головы/спины и ноги соседей перекрываются; индивидуальный Hit приходится читать в плотной группе. Больше света/outline не добавлялось.
- Six, **7,50–8,05 с**: штатные фиолетовые death puffs частично закрывают несколько коллапсов. Эффект исходного боя не изменялся.
- Single, **2,92 / 4,40 / 5,88 с**: реальные удары Feral; **4,58 / 5,28 с** — ответный урон и Hit; **6,02 с** — смерть. Six: **5 hits, 2 out_of_reach, 2 out_of_arc, 5 blocked** по реальным strike logs; основной исход боя совпал между разрешениями. Таймкоды из `frame/60` telemetry, без маркеров на изображении.
- Штатные body masks обоих акторов проверяют world, а не физическое столкновение enemy capsule с player capsule; атаки используют штатные range/arc проверки, враги разделяются существующим steering. Прямые жёсткие body collisions игрок/враг не включались. Сохранённый capsule не повторяет длинный контур модели Feral. Проверен зазор игрового тела у одного препятствия; полное покрытие пересечений всей геометрии с любыми props не выполнено. Эти ограничения исходной логики и покрытия надо отличать от контактов лап.
- Штатный melee может завершиться во время визуального Hit: обычное попадание не отменяет атаку Shadow. Поэтому допустимы удар и получение урона в одной серии кадров. Это сохранённое правило, а не привязка урона к клипу.
- Каденция Run на реальных 3,5 м/с выше контрольного art-preview. Близкие повторные попадания объединяются в текущую реакцию. Оба поведения требуют ручного боевого ревью; исходные ключи и B-амплитуда сохранены.

## Сохранность

Снимок `assets/models/feral_hit_stability/` не перезаписывался. Принятие B пользователем записано отдельно в `assets/models/feral_combat/approved_control.json`; прежние отчёты остаются историческими. Финальная сверка выполнена: из 1861 файла baseline изменён только run_all_tests.sh, причём побайтово подтверждено ровно одно добавление suite. Остальные 1860 файлов сохранены, удалённых нет. Все 180 файлов снимка A/B совпадают с его SHA-256; все 18 исходных Blender backups и 13 дополнительных копий в снимке сохранены. [Аудит](</Users/atfamily/Game Development/Purritual/assets/models/feral_combat/preservation_audit.json>). Разрешённое изменение прежнего файла — одна строка регистрации нового теста в run_all_tests.sh. Новые сцена, два presentation-адаптера, тест/инструменты и материалы находятся отдельно. Production, баланс, AI, combat, player/cats/boss/arena scripts и модель не редактируются. Нет commit/push/интеграции. Остановиться для пользовательского ревью реального боя.

API сверены с официальными [CharacterBody3D](https://docs.godotengine.org/en/stable/classes/class_characterbody3d.html), [Node/reparent](https://docs.godotengine.org/en/stable/classes/class_node.html), [AnimationPlayer](https://docs.godotengine.org/en/stable/classes/class_animationplayer.html), [Skeleton3D](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html), [Input](https://docs.godotengine.org/en/stable/classes/class_input.html) и [RenderingServer render timing](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-method-viewport-set-measure-render-time).
