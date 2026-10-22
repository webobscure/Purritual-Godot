# -*- coding: utf-8 -*-
"""Preservation, native-media validation, concise report and a three-video review page."""
from pathlib import Path
from html.parser import HTMLParser
import argparse
import hashlib
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_hit_impulse/review'
parser = argparse.ArgumentParser()
parser.add_argument('--final', action='store_true')
args = parser.parse_args()
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
def link(label, path):
    return f'[{label}](<{path}>)'

baseline = json.loads((OUT / 'preservation_baseline.json').read_text())
registration = 'suite "FERAL UPPER HIT IMPULSE (D13-B2)" feral_hit_impulse_test "\\[PASS\\]|\\[FAIL\\]|checks:|RESULT:" 170 yes\n'
old_runner = (OUT / 'run_all_tests.control.sh').read_text()
anchor = next(line for line in old_runner.splitlines(keepends=True) if line.startswith('suite "FERAL RUN RECOVERY'))
assert (ROOT / 'run_all_tests.sh').read_text() == old_runner.replace(anchor, anchor + registration)
changed = []
missing = []
finder_metadata = []
for name, digest in baseline.items():
    if name == 'run_all_tests.sh':
        continue
    path = ROOT / name
    if path.name == '.DS_Store':
        finder_metadata.append({'file': name, 'baseline_sha256': digest, 'current_sha256': sha(path) if path.is_file() else None})
        continue
    if not path.is_file():
        missing.append(name)
    elif sha(path) != digest:
        changed.append(name)
assert not changed and not missing, (changed, missing)
protected_count = len(baseline) - len(finder_metadata)
audit = {'result': 'PASS', 'protected_files': protected_count, 'changed_except_exact_test_registration': changed, 'missing': missing, 'allowed_change': 'run_all_tests.sh: exactly one added dev test suite; original copied to run_all_tests.control.sh', 'sources_control_candidate_blender_backups_unchanged': True, 'finder_metadata_excluded_from_source_audit': finder_metadata, 'finder_metadata_changes': [r['file'] for r in finder_metadata if r['baseline_sha256'] != r['current_sha256']]}
(OUT / 'preservation_audit.json').write_text(json.dumps(audit, indent=2))

manifest = json.loads((OUT / 'review_manifest.json').read_text())
shots = json.loads((OUT / 'capture_manifest.json').read_text())
assert len(shots) == 7
for row in shots:
    assert abs(row['phase'] - row['actual_phase']) < 1e-6
    assert row['impulse_script_sha256'] == sha(ROOT / 'scripts/dev/feral_hit_impulse_view.gd')
    assert row['preview_script_sha256'] == sha(ROOT / 'scripts/dev/feral_hit_impulse_preview.gd')
    assert row['sha256'] == sha(OUT / row['file'])
    log = (OUT / row['file'].replace('_source.mp4', '.log')).read_text()
    assert not re.search('ERROR|WARNING', log)
assert manifest['ab']['control_sha256'] == sha(ROOT / manifest['ab']['control_source'])
rows = [{'file': r['file'], 'sha256': r['sha256'], 'duration_s': None} for r in shots]
rows += manifest['clips'] + [manifest['ab'], manifest['reel']]
assert len(rows) == 16
cache_path = OUT / 'media_validation.json'
cache = {r['file']: r for r in json.loads(cache_path.read_text())['files']} if cache_path.exists() else {}
media = []
for row in rows:
    path = OUT / row['file']
    digest = sha(path)
    assert digest == row['sha256']
    if row['file'] in cache and cache[row['file']]['sha256'] == digest:
        media.append(cache[row['file']])
        continue
    probe = json.loads(subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height,r_frame_rate,nb_frames:format=duration', '-of', 'json', str(path)]))
    stream = probe['streams'][0]
    assert (stream['width'], stream['height'], stream['r_frame_rate']) == (800, 600, '60/1')
    if row.get('duration_s') is not None:
        assert abs(float(probe['format']['duration']) - row['duration_s']) < .02
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-i', str(path), '-f', 'null', '-'], check=True)
    media.append({'file': row['file'], 'sha256': digest, 'decode': 'PASS', **probe})
cache_path.write_text(json.dumps({'result': 'PASS', 'native_resolution': '800x600', 'fps': 60, 'decoded_videos': len(media), 'files': media}, indent=2))

data = json.loads((OUT / 'contact_measurements.json').read_text())
assert data['checks'] == 160 and data['failures'] == 0 and data['ab_conditions_equal']
focused = (OUT / 'focused.log').read_text()
assert 'checks: 160    failures: 0' in focused and focused.rstrip().endswith('RESULT: ALL PASS')
cases = data['cases']
equivalence = data['baseline_equivalence']
assert len(cases) == 12 and len(equivalence) == 12
assert all(r['simulation_equal'] and r['supports_equal'] and r['outside_impulse_pose_error'] == 0 for r in equivalence)
assert all(r['max_attachment_offset_error_m'] < .00001 for r in equivalence)
full = (OUT / 'regression.log').read_text()
match = re.search(r'REGRESSION: (\d+) suites, (\d+) checks, (\d+) failed', full)
passed = bool(match and int(match[3]) == 0 and full.rstrip().endswith('RESULT: ALL PASS'))
completed = bool(match and full.rstrip().endswith(('RESULT: ALL PASS', 'RESULT: FAILURES PRESENT')))
failed_suites = re.findall(r'^  failed: (.+)$', full, re.MULTILINE)
retry_path = OUT / 'enemy_load_retry.log'
retry_log = retry_path.read_text() if retry_path.exists() else ''
retry_match = re.search(r'REGRESSION: (\d+) suites, (\d+) checks, (\d+) failed', retry_log)
retry_passed = bool(retry_match and tuple(map(int, retry_match.groups())) == (1, 2, 0) and retry_log.rstrip().endswith('RESULT: ALL PASS'))
perf_only = bool(completed and int(match[3]) == 1 and failed_suites == ['ENEMY LOAD (headless)'])
def load_mean(log):
    value = re.search(r'LOAD\s+100 enemies: physics ([\d.]+) ms/tick', log)
    return float(value[1]) if value else None
performance_note = ''
if perf_only:
    performance_note = f'Полный прогон не полностью зелёный: ENEMY LOAD — {load_mean(full):.2f} мс при пороге 8 мс. Один изолированный повтор — {load_mean(retry_log):.2f} мс, PASS. Этот тест использует штатных противников, новый dev-слой в него не входит; оба журнала сохранены.' if retry_passed else 'Полный прогон содержит провал ENEMY LOAD; отдельный повтор пока не подтверждён.'
if args.final:
    assert completed and int(match[1]) == 51 and int(match[2]) == 2036, 'full regression incomplete or not expected final suite'
    # Packaging for visual review may preserve an explicitly reported load-gate
    # failure plus one passing isolated retry. Never relabel the full run PASS.
    assert passed or (perf_only and retry_passed), 'functional regression failed or load retry incomplete'
reg = f'{match[1]} suites / {match[2]} checks / {match[3]} failures' if match else 'RUNNING'
results = {'focused_checks': 160, 'focused_failures': 0, 'full_result': 'PASS' if passed else 'RUNNING', 'full_detail': reg, 'ab_initial_conditions_equal': True, 'all_six_phases_60_120_hz_recovery_equal': True, 'max_recovery_pose_difference': max(r['outside_impulse_pose_error'] for r in equivalence), 'min_original_run_cycles': min(r['unmodified_run_cycles'] for r in cases), 'max_locked_drift_m': max(r['locked_drift_m'] for r in cases), 'min_skinned_sole_m': min(r['skin_floor_m'] for r in cases), 'max_leg_transform_difference': max(r['max_leg_transform_error'] for r in equivalence), 'head_origin_peak_delta_m': [min(r['head_origin_delta_at_peak_m'] for r in equivalence), max(r['head_origin_delta_at_peak_m'] for r in equivalence)], 'visual_method': 'Frame-by-frame only; no continuous 1x recognition or weight approval', 'performance': 'Not measured; fixed-fps movie capture is not a production performance result'}
results['max_attachment_offset_error_m'] = max(r['max_attachment_offset_error_m'] for r in equivalence)
results['full_result'] = 'PASS' if passed else 'FAIL' if completed else 'RUNNING'
results['full_failed_suites'] = failed_suites
results['isolated_enemy_load_retry'] = {'result': 'PASS' if retry_passed else 'INCOMPLETE_OR_FAIL', 'full_run_physics_100_ms': load_mean(full), 'retry_physics_100_ms': load_mean(retry_log), 'gate_ms': 8, 'log': 'enemy_load_retry.log', 'new_feral_variant_in_benchmark': False}
(OUT / 'test_results.json').write_text(json.dumps(results, indent=2))
ab = manifest['ab']['file']
reel = manifest['reel']['file']
studio = manifest['studio']
report_path = ROOT / 'docs/reports/D13-B2-UPPER-HIT-IMPULSE.md'
phase_rows = '\n'.join(f'| {p:.2f} | совпадают | {link("Чистый 1×", OUT / next(r["file"] for r in manifest["clips"] if r["phase"] == p and r["view"] == "arena"))} |' for p in [.02, .18, .36, .54, .72, .90])
report = f'''# D13-B2 — один вариант отдачи Hit

Подготовлен один development-вариант. Контрольный кандидат восстановления, исходный Run, модель, пропорции и Ash сохранены. Остановлено для визуального одобрения; узнаваемость на 1× не объявляется подтверждённой.

## Изменение

Короткая согласованная отдача головы, шеи и лопаток меняет контур верхней части тела. Пик добавочного слоя — 80 мс; основной импульс спадает к 190 мс, небольшое обратное оседание достигает 16% при 280 мс, слой полностью исчезает к 440 мс. Общая длительность Hit — прежние 600 мс, момент восстановления сохранён.

Слой снимается перед каждым расчётным шагом и добавляется после него к видимой позе. Root, таз, позвоночник и грудная клетка им не двигаются; масштаб не меняется. Передние конечности сохраняют исходные глобальные трансформы при движении лопаток. Поиск фазы, постановка/освобождение лап, разгон и передача Run выполняются неизменённым контроллером.

Дополнительная проверка выявила повторное наследование поворота челюстью в первом черновике (смещение крепления до 3,2 мм). Исправлена только эта связь. Черновые код, записи и диагностика сохранены в {link('архиве черновика', ROOT / 'assets/models/feral_hit_impulse/history/draft_before_jaw_attachment_fix/feral_hit_impulse_view.gd')}; все семь актуальных проходов пересняты с исправлением.

Это {link('отдельный GDScript-слой', ROOT / 'scripts/dev/feral_hit_impulse_view.gd')}, без изменения GLB/Blender. API сверен с официальными [Skeleton3D](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html#class-skeleton3d-method-set-bone-global-pose), [Basis](https://docs.godotengine.org/en/stable/classes/class_basis.html), [Camera3D](https://docs.godotengine.org/en/stable/classes/class_camera3d.html) и [Light3D](https://docs.godotengine.org/en/stable/classes/class_light3d.html). Godot 4.7.2 stable.

## Материалы для одобрения

1. {link('A/B: текущий → новый, .18, игровая камера, 9,2 с', OUT / ab)}.
2. {link('Новый вариант, все шесть фаз, игровая камера, 27,6 с', OUT / reel)}.
3. {link('Студия ¾, .18, 6,5 с', OUT / studio)}.

Все три файла: native 800×600, 60 fps, нормальная скорость, без увеличения, кадрирования, изменения цвета/света, маркеров, надписей состояния, вспышек, outline, тряски камеры или добавленного звука. Одинаково скрыт только технический заголовок x8/y8/w360/h48. {link('Страница ревью', OUT / 'index.html')} не увеличивает видео выше ширины 800 CSS px.

A повторно использует точную прежнюю запись .18 на открытой дорожке. B использует ту же дорожку, настоящую игровую камеру, свет и входную фазу. В reel порядок .02 → .18 → .36 → .54 → .72 → .90; по 4,6 с на фазу, непрерывные 1,5–6,1 с исходного прохода, после каждого Hit больше трёх полных циклов Run. Монтаж только между проходами. Прежний видеопакет не пересоздавался.

## Проверки — отдельно от визуального вывода

- Фокусный запуск: **160 checks / 0 failures**. Существующие контактные проверки и сравнение с контролем для всех шести фаз при 60/120 Гц.
- Совпадают root-траектория, скорость, часы, выбранная фаза, момент восстановления и решения по опорам/переносам. Вне интервала добавочного импульса ошибка локальной позы — **0**. Максимальное отклонение точек крепления костей — **{results['max_attachment_offset_error_m']*1000:.6f} мм**, в пределах численной точности.
- После передачи исходному Run проверено минимум **{results['min_original_run_cycles']:.3f} цикла**. Контактные/суставные критерии и CPU-проверка деформированных стоп проходят на плоском полу.
- Условия A/B совпадают по камере, FOV, дорожке, параметрам 16 источников света, окружению, модели, Ash и длительности Hit. Фактические фазы входа записей проверены по журналам.
- Полная обязательная регрессия: **{reg}**. {performance_note} Новый suite зарегистрирован одной строкой; прежний runner сохранён. Основная сцена: 4000 кадров, 0 ошибок/предупреждений.
- Полное декодирование и metadata: **16 MP4 PASS**. Fixed-fps захваты не являются замером production performance.

{link('Результаты', OUT / 'test_results.json')} · {link('Контакты и сравнение фаз', OUT / 'contact_measurements.json')} · {link('Фокусный журнал', OUT / 'focused.log')} · {link('Полная регрессия', OUT / 'regression.log')} · {link('Единственный повтор ENEMY LOAD', OUT / 'enemy_load_retry.log')} · {link('Происхождение видео', OUT / 'review_manifest.json')}.

## Покадровый вывод и ограничения

В выбранных кадрах .18 меняется контур головы/шеи относительно контроля; в ¾ не увидел нового грубого разрыва шеи/плеча или деформации лап. Проверены выборки Hit и последующих циклов всех шести фаз. Это **только покадровая проверка**: естественность веса, короткие события между кадрами и узнаваемость удара на непрерывном 1× не подтверждены. Размер существа невелик, нижние лапы остаются тёмными.

Главный участок ручного ревью: 2,00–2,20 с полных клипов; в A/B — 0,50–0,70 с и 5,10–5,30 с. Изменение контура само по себе не доказывает, что остановка теперь воспринимается как удар. Полный набор других ракурсов и массовая нагрузка не переснимались.

{protected_count} прежних файлов источников и материалов сохранены, кроме одной строки регистрации теста. Служебные `.DS_Store` учтены отдельно; изменённых между ходами хешей — {len(audit['finder_metadata_changes'])}, эти файлы не исправлялись. {link('Аудит', OUT / 'preservation_audit.json')}. Контрольные версии, GLB, Blender/.blend1, production, AI, combat и баланс не изменены. Нет commit/push и интеграции.
'''
report_path.write_text(report)
videos = [(ab, 'A/B · текущий → новый · фаза .18 · 9,2 с'), (reel, 'Новый вариант · шесть фаз · 27,6 с'), (studio, 'Новый вариант · студия ¾ · фаза .18 · 6,5 с')]
sections = ''.join(f'<section><h2>{title}</h2><video controls playsinline loop preload="metadata" width="800" height="600" src="{filename}"></video><p><a href="{filename}">Чистый native MP4 · 1×</a></p></section>' for filename, title in videos)
page = f'''<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>PURRITUAL · Upper Hit impulse</title><style>:root{{color-scheme:dark;font-family:system-ui;background:#131820;color:#e0e6ef}}body{{max-width:860px;margin:auto;padding:24px}}p{{line-height:1.6;color:#bdc9d9}}a{{color:#c1d7f3}}h1{{font-size:27px}}h2{{font-size:20px;margin-top:36px}}video{{display:block;width:800px;max-width:100%;height:auto;background:#080b10}}.note{{border-left:3px solid #a89f88;padding-left:14px}}</style><h1>Feral · один вариант отдачи Hit</h1><p>Контроль восстановления сохранён. Native 800×600 · 60 fps · нормальная скорость. Дорожка, камера, освещение, модель и Ash совпадают. Внутри видео нет подписей состояния или маркеров.</p><p class="note">Проверка ассистента — только покадровая. Узнаваемость Hit и ощущение веса при непрерывном 1× требуют вашего визуального решения. Численные PASS этого не подтверждают.</p><p>A/B: сначала текущий кандидат, затем один новый вариант. Reel: .02 → .18 → .36 → .54 → .72 → .90, по 4,6 с, с минимум тремя циклами Run после каждого Hit.</p>{sections}<p>Пик добавочной отдачи: 80 мс; небольшое оседание: 280 мс; слой исчезает к 440 мс. Длительность Hit 600 мс и всё восстановление сохранены.</p><p>Focused: 160/160. Полная регрессия: {reg}. Передача исходному Run проверена отдельно от визуальной читаемости.</p><p><a href="../../../../docs/reports/D13-B2-UPPER-HIT-IMPULSE.md">Краткий отчёт</a> · <a href="test_results.json">Проверки</a> · <a href="review_manifest.json">Происхождение видео</a> · <a href="preservation_audit.json">Сохранность</a></p><p>Development-only. Без commit/push и интеграции. Ожидает визуального одобрения.</p></html>'''
(OUT / 'index.html').write_text(page)
class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.targets = []
    def handle_starttag(self, tag, attrs):
        self.targets += [v for k, v in attrs if k in ('href', 'src') and v]
links = Links()
links.feed(page)
assert all((OUT / name).is_file() for name in links.targets)
(OUT / 'review_validation.json').write_text(json.dumps({'static_links': 'PASS', 'native_video_targets': 3, 'maximum_display_width_css_px': 800, 'browser_ui_verified': False, 'visual_method': 'Frame-only'}, indent=2))
page = page.replace('Передача исходному Run проверена отдельно от визуальной читаемости.', performance_note + ' Передача исходному Run проверена отдельно от визуальной читаемости.')
(OUT / 'index.html').write_text(page)
print('UPPER_HIT_REVIEW_PACKAGE_VALID', len(media), 'videos;', protected_count, 'prior source/artifact files protected; exact test registration only;', reg, '; isolated ENEMY LOAD retry:', 'PASS' if retry_passed else 'not recorded')
