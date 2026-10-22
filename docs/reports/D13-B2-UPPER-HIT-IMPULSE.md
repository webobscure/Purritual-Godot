# D13-B2 — один вариант отдачи Hit

Подготовлен один development-вариант. Контрольный кандидат восстановления, исходный Run, модель, пропорции и Ash сохранены. Остановлено для визуального одобрения; узнаваемость на 1× не объявляется подтверждённой.

## Изменение

Короткая согласованная отдача головы, шеи и лопаток меняет контур верхней части тела. Пик добавочного слоя — 80 мс; основной импульс спадает к 190 мс, небольшое обратное оседание достигает 16% при 280 мс, слой полностью исчезает к 440 мс. Общая длительность Hit — прежние 600 мс, момент восстановления сохранён.

Слой снимается перед каждым расчётным шагом и добавляется после него к видимой позе. Root, таз, позвоночник и грудная клетка им не двигаются; масштаб не меняется. Передние конечности сохраняют исходные глобальные трансформы при движении лопаток. Поиск фазы, постановка/освобождение лап, разгон и передача Run выполняются неизменённым контроллером.

Дополнительная проверка выявила повторное наследование поворота челюстью в первом черновике (смещение крепления до 3,2 мм). Исправлена только эта связь. Черновые код, записи и диагностика сохранены в [архиве черновика](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/history/draft_before_jaw_attachment_fix/feral_hit_impulse_view.gd>); все семь актуальных проходов пересняты с исправлением.

Это [отдельный GDScript-слой](</Users/atfamily/Game Development/Purritual/scripts/dev/feral_hit_impulse_view.gd>), без изменения GLB/Blender. API сверен с официальными [Skeleton3D](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html#class-skeleton3d-method-set-bone-global-pose), [Basis](https://docs.godotengine.org/en/stable/classes/class_basis.html), [Camera3D](https://docs.godotengine.org/en/stable/classes/class_camera3d.html) и [Light3D](https://docs.godotengine.org/en/stable/classes/class_light3d.html). Godot 4.7.2 stable.

## Материалы для одобрения

1. [A/B: текущий → новый, .18, игровая камера, 9,2 с](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/hit_impulse_candidate_ab_018_800x600.mp4>).
2. [Новый вариант, все шесть фаз, игровая камера, 27,6 с](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/hit_impulse_candidate_six_phases_800x600.mp4>).
3. [Студия ¾, .18, 6,5 с](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/hit_impulse_candidate_studio_018_800x600.mp4>).

Все три файла: native 800×600, 60 fps, нормальная скорость, без увеличения, кадрирования, изменения цвета/света, маркеров, надписей состояния, вспышек, outline, тряски камеры или добавленного звука. Одинаково скрыт только технический заголовок x8/y8/w360/h48. [Страница ревью](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/index.html>) не увеличивает видео выше ширины 800 CSS px.

A повторно использует точную прежнюю запись .18 на открытой дорожке. B использует ту же дорожку, настоящую игровую камеру, свет и входную фазу. В reel порядок .02 → .18 → .36 → .54 → .72 → .90; по 4,6 с на фазу, непрерывные 1,5–6,1 с исходного прохода, после каждого Hit больше трёх полных циклов Run. Монтаж только между проходами. Прежний видеопакет не пересоздавался.

## Проверки — отдельно от визуального вывода

- Фокусный запуск: **160 checks / 0 failures**. Существующие контактные проверки и сравнение с контролем для всех шести фаз при 60/120 Гц.
- Совпадают root-траектория, скорость, часы, выбранная фаза, момент восстановления и решения по опорам/переносам. Вне интервала добавочного импульса ошибка локальной позы — **0**. Максимальное отклонение точек крепления костей — **0.000319 мм**, в пределах численной точности.
- После передачи исходному Run проверено минимум **4.714 цикла**. Контактные/суставные критерии и CPU-проверка деформированных стоп проходят на плоском полу.
- Условия A/B совпадают по камере, FOV, дорожке, параметрам 16 источников света, окружению, модели, Ash и длительности Hit. Фактические фазы входа записей проверены по журналам.
- Полная обязательная регрессия: **51 suites / 2036 checks / 1 failures**. Полный прогон не полностью зелёный: ENEMY LOAD — 17.51 мс при пороге 8 мс. Один изолированный повтор — 7.01 мс, PASS. Этот тест использует штатных противников, новый dev-слой в него не входит; оба журнала сохранены. Новый suite зарегистрирован одной строкой; прежний runner сохранён. Основная сцена: 4000 кадров, 0 ошибок/предупреждений.
- Полное декодирование и metadata: **16 MP4 PASS**. Fixed-fps захваты не являются замером production performance.

[Результаты](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/test_results.json>) · [Контакты и сравнение фаз](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/contact_measurements.json>) · [Фокусный журнал](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/focused.log>) · [Полная регрессия](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/regression.log>) · [Единственный повтор ENEMY LOAD](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/enemy_load_retry.log>) · [Происхождение видео](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/review_manifest.json>).

## Покадровый вывод и ограничения

В выбранных кадрах .18 меняется контур головы/шеи относительно контроля; в ¾ не увидел нового грубого разрыва шеи/плеча или деформации лап. Проверены выборки Hit и последующих циклов всех шести фаз. Это **только покадровая проверка**: естественность веса, короткие события между кадрами и узнаваемость удара на непрерывном 1× не подтверждены. Размер существа невелик, нижние лапы остаются тёмными.

Главный участок ручного ревью: 2,00–2,20 с полных клипов; в A/B — 0,50–0,70 с и 5,10–5,30 с. Изменение контура само по себе не доказывает, что остановка теперь воспринимается как удар. Полный набор других ракурсов и массовая нагрузка не переснимались.

1503 прежних файлов источников и материалов сохранены, кроме одной строки регистрации теста. Служебные `.DS_Store` учтены отдельно; изменённых между ходами хешей — 2, эти файлы не исправлялись. [Аудит](</Users/atfamily/Game Development/Purritual/assets/models/feral_hit_impulse/review/preservation_audit.json>). Контрольные версии, GLB, Blender/.blend1, production, AI, combat и баланс не изменены. Нет commit/push и интеграции.
