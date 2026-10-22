# -*- coding: utf-8 -*-
"""Validate and assemble the isolated Run recovery motion review (no production writes)."""
from pathlib import Path
from html.parser import HTMLParser
import json, hashlib, subprocess, re, tempfile, argparse
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/models/feral_run_recovery/review'
p=argparse.ArgumentParser();p.add_argument('--final',action='store_true');args=p.parse_args()
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
contacts=json.loads((OUT/'contact_measurements.json').read_text())
assert contacts['failures']==0 and contacts['checks']==98
fixed=[c for c in contacts['cases'] if c['mode']=='fixed']
assert len(fixed)==12
summary={
 'checks':contacts['checks'],'fixed_cases':len(fixed),
 'max_paw_step_60hz_m':max(c['max_paw_step_m'] for c in fixed if c['fps']==60),
 'max_paw_step_120hz_m':max(c['max_paw_step_m'] for c in fixed if c['fps']==120),
 'max_locked_drift_m':max(c['locked_drift_m'] for c in fixed),
 'min_skinned_sole_y_m':min(c['skin_floor_m'] for c in fixed),
 'max_joint_gap_m':max(c['max_joint_gap_m'] for c in fixed),
 'stale_lock_frames':sum(c['stale_lock_frames'] for c in fixed),
 'min_post_hit_cycles':min(c['post_hit_cycles'] for c in fixed),
 'min_unmodified_run_cycles':min(c['unmodified_run_cycles'] for c in fixed),
 'max_unmodified_phase_error':max(c['unmodified_phase_error'] for c in fixed),
 'min_hind_push_travel_m':min(c['hind_push_travel_m'] for c in fixed),
 'hind_contact_s_range':[min(c['first_hind_contact_s'] for c in fixed),max(c['first_hind_contact_s'] for c in fixed)],
 'max_hit_pose_position_change_m':max(c['hit_position_error'] for c in fixed),
 'max_hit_basis_error':max(c['hit_basis_error'] for c in fixed),
 'max_locked_basis_drift':max(c['locked_basis_drift'] for c in fixed),
 'max_source_body_phase_error':max(c['source_body_error'] for c in fixed),
 'resume_phases':sorted(set(c['resume_phase'] for c in fixed)),
}
(OUT/'contact_summary.json').write_text(json.dumps(summary,indent=2))
records=json.loads((OUT/'capture_manifest.json').read_text());assert len(records)==30
for field,path in [('controller_sha256','scripts/dev/feral_run_recovery_view.gd'),('preview_sha256','scripts/dev/feral_run_recovery_preview.gd')]:
 assert all(r[field]==digest(ROOT/path) for r in records),(field,'captures use stale source')
cache={r['file']:r for r in json.loads((OUT/'media_validation.json').read_text())['files']} if (OUT/'media_validation.json').exists() else {}
media=[]
for record in records:
 log=(OUT/(record['name']+'.log')).read_text();assert not re.search('ERROR|WARNING',log),record['name']
 record['actual_events']=re.findall(r'RECOVERY_EVENT t=(\S+) actual_entry_phase=(\S+)',log)
 for kind in ['clean','marked','slow']:
  path=OUT/(record['name']+'_'+kind+'.mp4');sha=digest(path)
  if path.name in cache and cache[path.name]['sha256']==sha:media.append(cache[path.name]);continue
  probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,r_frame_rate,nb_frames:format=duration','-of','json',str(path)]))
  assert (probe['streams'][0]['width'],probe['streams'][0]['height'])==tuple(map(int,record['resolution'].split('x')))
  assert probe['streams'][0]['r_frame_rate']==('30/1' if kind=='slow' else '60/1')
  assert abs(float(probe['format']['duration'])-float(record['probe']['format']['duration'])*(2 if kind=='slow' else 1))<.07
  subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-i',str(path),'-f','null','-'],check=True)
  media.append({'file':path.name,'sha256':sha,'decode':'PASS',**probe})
(OUT/'media_validation.json').write_text(json.dumps({'result':'PASS','captures':len(records),'decoded_files':len(media),'files':media},indent=2))
(OUT/'capture_events.json').write_text(json.dumps([{'name':r['name'],'events':r['actual_events']} for r in records],indent=2))
base=json.loads((OUT/'preservation_baseline.json').read_text());changed=[];missing=[]
for name,sha in base.items():
 path=ROOT/name
 if not path.is_file():missing.append(name)
 elif digest(path)!=sha:changed.append(name)
assert changed==['run_all_tests.sh'] and not missing,(changed,missing)
(OUT/'preservation_audit.json').write_text(json.dumps({'result':'PASS','protected_existing_files':len(base),'changed':changed,'missing':missing,'note':'Only one development test registration was added. Previous Run/Hit sources, clips, Ash, all earlier review files and Blender backups retain their original bytes.'},indent=2))
full=(OUT/'regression.log').read_text();match=re.search(r'REGRESSION: (\d+) suites, (\d+) checks, (\d+) failed',full)
passed=bool(match and int(match[3])==0 and full.rstrip().endswith('RESULT: ALL PASS'))
if args.final:assert passed,'full regression is not complete/pass'
reg=f'{match[1]} suites / {match[2]} checks / {match[3]} failures' if match else 'running'
(OUT/'regression_summary.json').write_text(json.dumps({'result':'PASS' if passed else 'RUNNING','detail':reg,'focused_checks':98},indent=2))
# Diagram is measured contact data, not an illustration substituted for motion evidence.
colors={'FL':'#becde0','FR':'#92abc8','HL':'#c6bc9f','HR':'#9db4a4'}
svg=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 980 535"><rect width="980" height="535" fill="#171c24"/><style>text{font:14px sans-serif;fill:#d0d8e3}</style>']
for group,c in enumerate([contacts['cases'][0],contacts['cases'][4]]):
 y=45+group*250;svg.append(f'<text x="20" y="{y-15}">{c["mode"]} · actual entry {c["actual_entry_phase"]:.3f} · resume {c["resume_phase"]:.3f}</text>')
 rows=[r for r in c['trace'] if 2.58<=r['t']<=3.4]
 for i,foot in enumerate(colors):
  yy=y+i*40;svg.append(f'<text x="20" y="{yy+20}">{foot}</text>')
  for r in rows:
   x=90+(r['t']-2.58)/.82*850;locked=r['feet'][foot]['lock'];stance=r['feet'][foot]['stance']
   svg.append(f'<rect x="{x:.2f}" y="{yy}" width="18" height="25" fill="{colors[foot] if locked else "#303c4a"}" stroke="{"#d27272" if locked and not stance else "none"}"/>')
 for t in [2.6,2.8,3.0,3.2,3.4]:
  x=90+(t-2.58)/.82*850;svg.append(f'<text x="{x:.2f}" y="{y+188}">{t:.1f}s</text>')
svg.append('<text x="20" y="525">Light = planted world target · dark = free paw · red border = lock outside source stance</text></svg>')
(OUT/'contact_timeline.svg').write_text(''.join(svg))
ablations=''.join(f'| {c["mode"]} | {c["resume_phase"]:.3f} | {c["stale_lock_frames"]} | {c["max_paw_step_m"]*1000:.1f} |\n' for c in contacts['cases'][:5])
report=f'''# D13-B2 — восстановление Run после Hit

Статус: development-прототип, ожидает визуального ревью. Исправляется только выход из Hit в Run. Модель, Ash, исходные GLB/Blender, текущая реакция Hit и production сохранены. Коммитов и push нет.

## Что изменено

В прежнем контроллере поиск фазы ориентировался на текущие опоры в узком окне, затем 240 мс смешивались все локальные позы костей с застывшим скелетом после Hit. Проверка досягаемости могла запускать новую постановку раньше проверки переноса, а незавершённый шаг мог пережить смену фазы. Контроллер оставался в этом режиме и после окончания смешивания.

Новый контроллер наследует сохранённую реакцию. Для первого шага выбирается цельная поза исходного Run в окне передней опоры и переноса задних лап: 16 кандидатов, оценка обеих передних лап с меньшим весом задних. Корпус, плечи, таз и конечности семплируются одним временем. Только корпус сглаживается 120 мс; позиции лап переводятся в мировом пространстве через видимый перенос. Задние собираются за 180 мс, недоставленная передняя — за 100 мс. Позиция и ориентация существующей опоры сохраняются до начала переноса. Освобождение по фазе выполняется до проверок досягаемости; повторная постановка в том же исчерпанном интервале опоры запрещена.

Разгон занимает 380 мс. Во время начального сбора часы Run идут от 0,55 до 1,0 скорости клипа, поэтому задние успевают принять вес до полного разгона. После 550 мс и завершения переносов управление возвращается исходному Run и его исходной коррекции контактов. Ключи самого Run не редактировались. Это первый переходный шаг, а не новый цикл бега.

## Контроли и независимые эксперименты

Исходный Run записан без Hit: `single_run_raw_run_side_*`. Прежняя реакция/восстановление — `control`; её исходный контроллер не менялся. Все абляции сохраняют одну и ту же реакцию до выхода из Hit. `no_search` отключает только прежний поиск фазы; `no_holds` — слой удержания и его вспомогательные переносы после Hit (остаётся вертикальная защита от пола); `neither` отключает оба. `fixed` — предлагаемое исправление. Сравнивать сначала чистые записи на нормальной скорости, особенно 2,6–3,0 с.

Фаза .18, точный накопительный тайминг видео при 60 Гц. Количество ниже — число пар «кадр × лапа», в которых сохранялась опора вне source stance, за весь пост-Hit проход, а не число отдельных ошибок. Большой максимум перемещения контроля включает поздние срывы досягаемости в расширенном проходе; это не средняя скорость лапы.

| Вариант | Фаза выхода | Опора вне stance | Макс. шаг лапы за кадр, мм |
|---|---:|---:|---:|
{ablations}
Две пары у `no_holds` и `neither` приходятся на сохранённый кадр передачи из Hit до первого вычисления восстановленного движения; после него удержание отключено полностью.

Отключение поиска само по себе не исправляет затянутые опоры. Отключение опор снимает их ограничение, но теряет физическую фиксацию и не создаёт отдельного принятия веса перед разгоном. В исправлении первым принимают вес передние, затем задние проходят под таз и дают толчок. Выбранные фазы по всем проверкам: {', '.join(f'{v:.3f}' for v in summary['resume_phases'])}; это не поиск независимой фазы для каждой конечности.

## Видео

[Локальная страница сравнений](../../assets/models/feral_run_recovery/review/index.html) содержит native 800×600 и 1280×720, боковой и ¾ studio, настоящую арену с неизменённой игровой камерой, крупный проход по фиксированной мировой сетке 0,25 м и дополнительный общий план с неподвижной камерой. Перемещение задаёт только development actor. Сетка/метки добавлены исключительно в студию.

Одиночный проход длится 6,5 с: Run → Hit около 2,0 с → восстановление → более четырёх циклов исходного Run. Ролики `phases` содержат шесть отдельных непрерывных проходов по 6,5 с; между случаями есть монтажный сброс. В каждом случае после Hit показано минимум три полных цикла. Номинальные входы: .02, .18, .36, .54, .72, .90. Точные события/фазы вынесены в `capture_events.json`.

Варианты `clean` без HIT-метки; `marked` добавляет короткий импульс внизу кадра; `slow` — те же кадры в 0,5× (60 fps исходник, 30 уникальных кадров/с воспроизведения). HIT-метка не используется как доказательство читаемости. 30 чистых захватов / 90 видео, все полностью декодированы и проверены по размеру/длительности/fps.

## Проверки

`./run_tests.sh res://tests/feral_run_recovery_test.tscn`: **98 checks, 0 failures**. Точный исходный случай проверен первым; затем остальные пять фаз, все шесть — при 120 Гц. Контакты наблюдаются более пяти циклов. Измеряются опорные мировые цели, траектории лап, целостность суставов, совпадение фазы корпуса с исходным Run и CPU skinning реальных вершин стоп (rest Y < 0,13 м, четыре влияния). Геометрия стоп семплируется раз в четыре шага; это не непрерывный collision solver.

- Максимальный дрейф фиксированной лапы: {summary['max_locked_drift_m']*1000:.6f} мм.
- Удержаний вне фазы опоры в исправлении: {summary['stale_lock_frames']}.
- Минимальная высота проверенной деформированной стопы: +{summary['min_skinned_sole_y_m']*1000:.3f} мм.
- Максимальное нарушение связности суставов: {summary['max_joint_gap_m']*1000:.3f} мм.
- Максимальное перемещение лапы за один шаг: {summary['max_paw_step_60hz_m']*1000:.2f} мм при 60 Гц / {summary['max_paw_step_120hz_m']*1000:.2f} мм при 120 Гц. Это включает быстрый перенос; не равно скольжению опоры.
- Первая задняя опора через {summary['hind_contact_s_range'][0]:.3f}–{summary['hind_contact_s_range'][1]:.3f} с после начала восстановления, до полного разгона. При сохранённой задней опоре actor проходит минимум {summary['min_hind_push_travel_m']:.3f} м, таз пересекает её по направлению движения — проверяется не только факт остановки лапы.
- Минимум {summary['min_post_hit_cycles']:.2f} циклов по часам Run после Hit; из них {summary['min_unmodified_run_cycles']:.2f} циклов уже после возврата полностью исходному Run. Максимальная ошибка приращения фазы после передачи: {summary['max_unmodified_phase_error']:.8f}.
- Позы сохранённой реакции до восстановления совпадают с контролем: позиционная ошибка {summary['max_hit_pose_position_change_m']:.8f} м, ошибка базиса вращений {summary['max_hit_basis_error']:.8f}.
- Ориентация опорной лапы в новом первом шаге стабильна: максимальная ошибка базиса {summary['max_locked_basis_drift']:.8f}.

Полная регрессия (`./run_all_tests.sh`): **{reg}**. Полный лог, JSON контактов, временная диаграмма, результаты декодирования и проверка сохранности доступны из страницы ревью.

## Стоимость и ограничения

Те же 13 910 треугольников, 27 костей, четыре материала. Новых текстур, сеток и анимационных клипов нет; это отдельный presentation controller. 16 проб позы выполняются один раз на выходе из Hit. Нагрузочный тест именно нового Feral-перехода и production benchmark не проводились; результаты прежнего performance-прохода нельзя автоматически переносить на этот переход. Штатный headless Enemy Load в регрессии относится к существующим production-противникам, которые этот Feral не используют.

Элементы страницы ревью и все 90 динамических video targets проверены офлайн; управление в настоящем браузере автоматизацией не проверялось.

Контактные допуски измерены на плоском полу, отдельная арена проверяется видеозаписями. Нет гарантии для любого рельефа, произвольного FPS, поворота во время Hit или всех возможных повторных прерываний. Метод подбирает позу по опорам, не моделирует силы и центр масс физическим симулятором. Проверки не заменяют визуальное решение о весе и естественности первого толчка. Контрольный старый режим намеренно сохранён со своими поздними срывами в длинном проходе. Полный автоматический аудит самопересечений здесь не добавлялся.

Проверка сохранности: {len(base)} существующих файлов, включая предыдущие источники, видео и Blender backups; единственное разрешённое изменение — регистрация новой suite в `run_all_tests.sh`. Production сцены/AI/combat/баланс не изменялись. Не было commit/push.

API сверены с официальной документацией: [AnimationPlayer](https://docs.godotengine.org/en/stable/classes/class_animationplayer.html), [Skeleton3D](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html). Поза bone global хранится относительно скелета; мировая опора переводится через transform скелета. В этом прямолинейном проходе ориентация actor не меняется.

Остановлено для визуального ревью; интеграция не выполняется автоматически.
'''
(ROOT/'docs/reports/D13-B2-RUN-RECOVERY.md').write_text(report)
page='''<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>PURRITUAL · Run recovery</title>
<style>:root{color-scheme:dark;background:#131820;color:#d9e1eb;font-family:system-ui}*{box-sizing:border-box}body{max-width:1320px;margin:auto;padding:28px}h1{font-size:28px}h2{margin-top:34px;font-size:21px}p{max-width:960px;line-height:1.6;color:#b8c4d3}a{color:#bfd7f2}button,select{font:inherit;padding:8px;background:#253244;color:#e1eaf5;border:1px solid #667d96;border-radius:5px;cursor:pointer}button[aria-pressed=true]{background:#526b86}.controls{display:flex;gap:10px;flex-wrap:wrap;margin:16px 0;align-items:center}video{width:100%;display:block;max-width:1280px;background:#090c10}.native{max-width:800px}table{border-collapse:collapse}td,th{padding:10px;border-bottom:1px solid #3e4c5d;text-align:left}.small{font-size:13px}img{max-width:980px;width:100%}</style>
<p class="small">PURRITUAL 3D · D13-B2 · DEVELOPMENT ONLY · ОЖИДАЕТ ВИЗУАЛЬНОГО РЕВЬЮ</p><h1>Первый шаг после Hit</h1>
<p>Контрольный Run и прежняя реакция сохранены. Исправление собирает задние лапы под таз перед толчком, освобождает опоры к переносу и возвращает исходный Run после первого переходного шага. Модель и Ash не менялись.</p>
<div class="controls"><a href="#compare">Сравнение</a><a href="#ablation">Раздельные эксперименты</a><a href="#phases">Другие фазы</a><a href="#grid">Мировая сетка</a><a href="../../../../docs/reports/D13-B2-RUN-RECOVERY.md">Отчёт</a></div>
<h2 id="compare">Сначала нормальная скорость, без метки</h2><p>Hit около 2,0 с; участок ревью — 2,6–3,0 с. После первого переходного шага остаётся более четырёх циклов исходного Run. Переключение вариантов сохраняет время просмотра.</p>
<div class="controls"><select id="res"><option>800x600</option><option>1280x720</option></select><select id="view"><option value="side">Studio · сбоку</option><option value="threequarter">Studio · ¾</option><option value="arena">Arena · игровая камера</option><option value="grid">Крупно · мировая сетка</option></select><select id="kind"><option value="clean">1× · без метки</option><option value="marked">1× · событие отмечено</option><option value="slow">0,5× · событие отмечено</option></select></div>
<div class="controls"><button id="control">1 · Прежняя версия</button><button id="fixed" aria-pressed="true">2 · Исправление</button><button id="jump">Смотреть с 1,7 с</button><a id="mainLink">Открыть видео</a></div><div id="mainStage" class="native"><video id="main" controls loop playsinline preload="metadata"></video></div>
<h2 id="ablation">Поиск фазы и удержание лап — отдельно</h2><p>Эти варианты изменяют только восстановление прежнего контроллера. Во всех четырёх случаях реакция до восстановления одна и та же. Отключение удержания — диагностический контроль с потерей фиксации лап, а не предлагаемое решение.</p>
<div class="controls"><select id="experiment"><option value="control">Поиск ON · удержание ON · контроль</option><option value="no_search">Поиск OFF · удержание ON</option><option value="no_holds">Поиск ON · удержание OFF</option><option value="neither">Поиск OFF · удержание OFF</option><option value="fixed">Исправленный первый шаг</option><option value="raw_run">Исходный Run · без Hit</option></select><button id="experimentJump">Смотреть с 1,7 с</button></div><div id="experimentStage" class="native"><video id="experimentVideo" controls loop playsinline preload="metadata"></video></div>
<h2 id="phases">Шесть входных фаз после исправления исходного случая</h2><p>Каждый эпизод — непрерывные 6,5 с: Run → Hit → первый шаг → более четырёх циклов исходного Run. Между эпизодами есть сброс. Номинальные фазы: .02, .18, .36, .54, .72, .90.</p><div class="controls"><select id="phaseView"><option value="side">Studio · сбоку</option><option value="arena">Arena · игровая камера</option></select><span id="phaseButtons"></span></div><div id="phaseStage" class="native"><video id="phaseVideo" controls loop playsinline preload="metadata"></video></div>
<h2 id="grid">Контакт с неподвижной мировой сеткой</h2><p>Сетка 0,25 м и метровые подписи закреплены на полу; крупная камера следует за движением. Дополнительный общий план использует полностью неподвижную камеру и показывает весь путь без смены кадра.</p><div class="controls"><select id="gridView"><option value="grid">Крупный проход</option><option value="overview">Неподвижная камера · весь путь</option></select></div><div id="gridStage" class="native"><video id="gridVideo" controls loop playsinline preload="metadata"></video></div>
<h2>Контактные измерения</h2><img src="contact_timeline.svg" alt="Прежние и исправленные опоры по времени"><p>Светлое — фиксированная опора; тёмное — свободная лапа; красный контур — удержание вне source stance. Диаграмма дополняет видео, но не заменяет визуальную оценку первого толчка.</p>
<table><tr><th>Проверка</th><th>Результат</th></tr><tr><td>Focused</td><td>98 checks · PASS</td></tr><tr><td>Полная регрессия</td><td>REGRESSION</td></tr><tr><td>Native video</td><td>30 чистых захватов · 90 видео · decode PASS</td></tr><tr><td>Предыдущие файлы</td><td>1128 защищённых · без изменений, кроме регистрации suite</td></tr></table>
<div class="controls"><a href="contact_summary.json">Контакты</a><a href="contact_measurements.json">Полные траектории</a><a href="capture_events.json">Точные фазы событий</a><a href="media_validation.json">Видео</a><a href="preservation_audit.json">Сохранность</a><a href="focused.log">Focused log</a><a href="regression.log">Полная регрессия</a><a href="../../../../scenes/dev/feral_run_recovery_preview.tscn">Dev scene</a><a href="../../feral_hit/review/index.html">Сохранённое предыдущее ревью</a></div>
<p class="small">Development-only. Прямолинейное движение; численные проверки контакта выполняются на плоском полу. Произвольный рельеф, повороты и все повторные прерывания не сертифицированы. Нового production performance теста нет. Без commit/push. Остановлено для визуального решения.</p>
<script>
const $=id=>document.getElementById(id);let revision='fixed',oldTempo=1;const tempo=()=>$('kind').value==='slow'?2:1;
function seek(v,t,play=false){const f=()=>{v.currentTime=Math.min(t,Math.max(0,(v.duration||t+1)-.04));if(play)v.play().catch(()=>{});};if(v.readyState>=1)f();else v.addEventListener('loadedmetadata',f,{once:true});}
function source(v,name,keep=true,priorTempo=tempo()){if(v.getAttribute('src')===name)return;const t=keep?v.currentTime/priorTempo:0,play=!v.paused;v.pause();v.src=name;seek(v,t*tempo(),play);}
function file(rev,view='side',sequence='single'){return sequence+'_run_'+rev+'_'+view+'_'+$('res').value+'_'+$('kind').value+'.mp4';}
function refresh(keep=true,priorTempo=tempo()){source($('main'),file(revision,$('view').value),keep,priorTempo);$('mainLink').href=file(revision,$('view').value);source($('experimentVideo'),file($('experiment').value),keep,priorTempo);source($('phaseVideo'),file('fixed',$('phaseView').value,'phases'),keep,priorTempo);source($('gridVideo'),file('fixed',$('gridView').value),keep,priorTempo);for(const id of ['mainStage','experimentStage','phaseStage','gridStage'])$(id).classList.toggle('native',$('res').value==='800x600');for(const id of ['control','fixed'])$(id).setAttribute('aria-pressed',id===revision);}
$('control').onclick=()=>{revision='control';refresh();};$('fixed').onclick=()=>{revision='fixed';refresh();};$('kind').onchange=()=>{const prior=oldTempo;oldTempo=tempo();refresh(true,prior);};for(const id of ['res','view','phaseView','gridView'])$(id).onchange=()=>refresh(false);$('experiment').onchange=()=>refresh();$('jump').onclick=()=>seek($('main'),1.7*tempo(),true);$('experimentJump').onclick=()=>seek($('experimentVideo'),1.7*tempo(),true);[.02,.18,.36,.54,.72,.90].forEach((p,i)=>{const b=document.createElement('button');b.textContent=p.toFixed(2);b.onclick=()=>seek($('phaseVideo'),(i*6.5+1.7)*tempo(),true);$('phaseButtons').appendChild(b);});document.addEventListener('keydown',e=>{if(e.key==='1')$('control').click();if(e.key==='2')$('fixed').click();});refresh(false);
</script></html>'''.replace('REGRESSION',reg)
(OUT/'index.html').write_text(page)
class Links(HTMLParser):
 def __init__(self):super().__init__();self.links=[]
 def handle_starttag(self,tag,attrs):self.links.extend(v for k,v in attrs if k in ['src','href'] and v and not v.startswith(('#','http:','https:')))
l=Links();l.feed(page);assert all((OUT/link).exists() for link in l.links),l.links
with tempfile.TemporaryDirectory() as tmp:
 js=Path(tmp)/'review.js';js.write_text(page.split('<script>')[1].split('</script>')[0]);subprocess.run(['node','--check',str(js)],check=True)
for res in ['800x600','1280x720']:
 for kind in ['clean','marked','slow']:
  for rev in ['control','fixed']:
   for view in ['side','threequarter','arena','grid']:assert (OUT/f'single_run_{rev}_{view}_{res}_{kind}.mp4').exists()
  for rev in ['control','no_search','no_holds','neither','fixed','raw_run']:assert (OUT/f'single_run_{rev}_side_{res}_{kind}.mp4').exists()
  for view in ['side','arena']:assert (OUT/f'phases_run_fixed_{view}_{res}_{kind}.mp4').exists()
  assert (OUT/f'single_run_fixed_overview_{res}_{kind}.mp4').exists()
subprocess.run(['node',str(ROOT/'tools/check_feral_run_recovery_review.js')],check=True)
(OUT/'review_validation.json').write_text(json.dumps({'javascript_syntax':'PASS','static_links':'PASS','dynamic_video_targets':'PASS','offline_control_smoke':'PASS','browser_ui_verified':False,'limitation':'Interactive controls validated offline; local-file browser automation is unavailable.'},indent=2))
print('RECOVERY_PACKAGE_OK',len(media),'decoded videos;',len(base),'protected files;',reg)
