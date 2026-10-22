# -*- coding: utf-8 -*-
"""Final frame-based review, source preservation, native-media checks, and human 1x review page."""
from pathlib import Path
from html.parser import HTMLParser
import json,hashlib,subprocess,re,os,argparse,tempfile
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_final_review/review'
p=argparse.ArgumentParser();p.add_argument('--final',action='store_true');args=p.parse_args()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
control=json.loads((OUT/'candidate_control.json').read_text())
for field,path in [('controller_sha256','scripts/dev/feral_run_recovery_view.gd'),('preview_sha256','scripts/dev/feral_run_recovery_preview.gd'),('clip_sha256',control['clip'])]:assert sha(ROOT/path)==control[field]
base=json.loads((OUT/'preservation_baseline.json').read_text());changed=[];missing=[]
for path,digest in base.items():
 f=ROOT/path
 if not f.is_file():missing.append(path)
 elif sha(f)!=digest:changed.append(path)
assert not changed and not missing,(changed,missing)
(OUT/'preservation_audit.json').write_text(json.dumps({'result':'PASS','protected_files':len(base),'changed':changed,'missing':missing,'candidate_controller_unchanged':True,'approved_single_018_clip_unchanged':True,'includes_blender_backups':True},indent=2))
a=json.loads((OUT/'review_clips.json').read_text());b=json.loads((OUT/'clear_review_clips.json').read_text());clips=a['clips']+b['clips'];assert len(clips)==48
for row in clips:
 assert abs(row['phase']-row['actual_entry_phase'])<1e-6,row
 assert sha(ROOT/row['source'])==row['source_sha256']
 assert sha(OUT/row['file'])==row['sha256']
 row['source_href']=os.path.relpath(ROOT/row['source'],OUT)
 for label in ['controller_sha256','preview_sha256']:row[label]=control[label]
shots=json.loads((OUT/'new_capture_manifest.json').read_text())+json.loads((OUT/'clear_arena_manifest.json').read_text());assert len(shots)==22
for row in shots:
 assert row['controller_sha256']==control['controller_sha256'] and row['preview_sha256']==control['preview_sha256']
 assert abs(row['phase']-row['actual_phase'])<1e-6
 log=(OUT/Path(row['file'].replace('_clean.mp4','.log'))).read_text();assert not re.search('ERROR|WARNING',log)
media=[]
old=json.loads((OUT/'media_validation.json').read_text())['files'] if (OUT/'media_validation.json').exists() else []
cache={r['file']:r for r in old}
paths=[(r['file'],r['resolution'],6.5) for r in clips]+[(x['reel']['file'],'800x600',27.6) for x in [a,b]]+[(r['file'],r['resolution'],None) for r in shots]
assert len(paths)==72
for name,res,duration in paths:
 path=OUT/name;digest=sha(path)
 if name in cache and cache[name]['sha256']==digest:media.append(cache[name]);continue
 probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,r_frame_rate,nb_frames:format=duration','-of','json',str(path)]))
 stream=probe['streams'][0];assert (stream['width'],stream['height'])==tuple(map(int,res.split('x')))
 assert stream['r_frame_rate']=='60/1'
 if duration is not None:assert abs(float(probe['format']['duration'])-duration)<.02
 subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-i',str(path),'-f','null','-'],check=True)
 media.append({'file':name,'sha256':digest,'decode':'PASS',**probe})
(OUT/'media_validation.json').write_text(json.dumps({'result':'PASS','uncued_clips':48,'compact_reels':2,'new_final_engine_captures':22,'decoded_videos':len(media),'files':media},indent=2))
findings=json.loads((OUT/'visual_findings.json').read_text())
contacts=json.loads((ROOT/'assets/models/feral_run_recovery/review/contact_measurements.json').read_text());assert contacts['checks']==98 and contacts['failures']==0
focused=(OUT/'focused.log').read_text();assert 'checks: 98    failures: 0' in focused and focused.rstrip().endswith('RESULT: ALL PASS')
(OUT/'contact_result_snapshot.json').write_text(json.dumps(contacts,indent=2))
summary=json.loads((ROOT/'assets/models/feral_run_recovery/review/contact_summary.json').read_text())
full=(OUT/'regression.log').read_text();match=re.search(r'REGRESSION: (\d+) suites, (\d+) checks, (\d+) failed',full)
passed=bool(match and int(match[3])==0 and full.rstrip().endswith('RESULT: ALL PASS'))
if args.final:assert passed,'full regression not complete/pass'
reg=f'{match[1]} suites / {match[2]} checks / {match[3]} failures' if match else 'RUNNING'
(OUT/'test_results.json').write_text(json.dumps({'focused_checks':98,'focused_failures':0,'full_result':'PASS' if passed else 'RUNNING','full_detail':reg,'visual_method':'frame-by-frame only; not normal-speed perceptual approval','numeric_contact_summary':summary},indent=2))
views={'side':'Бок','threequarter':'¾','arena':'Арена: исходная дорожка','arena_clear':'Арена: открытая дорожка'}
def links(phase,res,md=True):
 vals=[]
 for view,label in views.items():
  row=next(r for r in clips if r['phase']==phase and r['resolution']==res and r['view']==view)
  vals.append(f'[{label}](../../assets/models/feral_final_review/review/{row["file"]})' if md else f'<a href="{row["file"]}">{label}</a>')
 return ' · '.join(vals)
table='\n'.join(f'| {r["phase"]:.2f} | {r["first_stride"]} {r["subsequent_cycles"]} | {links(r["phase"],"800x600")} | {links(r["phase"],"1280x720")} |' for r in findings['phases'])
reelmap='\n'.join(f'| {r["phase"]:.2f} | {r["reel_start_s"]:.1f}–{r["reel_start_s"]+4.6:.1f} | {r["reel_start_s"]+.48:.2f}–{r["reel_start_s"]+.74:.2f} | {r["reel_start_s"]+1.1:.1f}–{r["reel_start_s"]+1.6:.1f} |' for r in findings['phases'])
report=f'''# D13-B2 — финальная проверка Hit → Run

**Кандидат сохранён. Анимационных правок в этом проходе нет. Финальное визуальное одобрение не объявляется.**

Ограничение метода: доступна только покадровая проверка — последовательности кадров, полные native кадры игровой камеры и увеличенные аналитические вырезки. Я не воспринимал непрерывное воспроизведение видео на 1×. Поэтому не подтверждаю естественность веса, отсутствие любого краткого snap между выборочными кадрами или уверенное распознавание Hit на нормальной скорости. Файлы нормальной скорости предоставлены для такого ручного ревью. Численные проверки вынесены отдельно и не заменяют визуальное решение.

## Кандидат и достаточность исходных записей

Условно одобренный `single_run_fixed_side_800x600_clean.mp4` фазы .18 сохранён байт-в-байт, как и контроллер, исходный Run, текущая реакция, Ash, GLB/Blender и backups. SHA-256 контроллера: `{control['controller_sha256']}`. Проверены хеши всех 90 прежних видео; новый пакет использует тот же кандидат.

В старом составном reel эпизод с подписью .18 фактически входил на .15619047578501 — это погрешность инициализации записи после сброса эпизода, не дефект новой анимации. Для .18 во всех исходных ракурсах использованы точные одиночные записи. Старые файлы не переписаны. Все 48 клипов этого ревью имеют проверенную фактическую фазу .02/.18/.36/.54/.72/.90.

Повторно использованы 26 существующих записей/эпизодов. Сняты только 10 отсутствовавших ¾ ракурсов (пять фаз × два разрешения) и 12 дополнительных проходов по открытой дорожке игровой камеры. Выбор открытой дорожки предварительно проверен одним пробным запуском .18. Весь прежний пакет не пересоздавался.

Исходная дорожка проходит за существующим деревом примерно на 4,3–5,1 с. Она сохранена для реальной оценки читаемости. Дополнительная дорожка меняет только координату dev-актёра: Z от `centre+1.8` к `centre−2.8`. Камера/FOV, игрок для масштаба, арена, дерево, освещение и материал не перемещались и не менялись. Это другой участок существующего светового поля; его нельзя выдавать за улучшение читаемости анимации. Он нужен, чтобы дерево не закрывало последующие циклы. Новый скрипт — только `scripts/dev/feral_final_review_preview.gd`.

## Визуальные выводы по фазам — предварительные, по кадрам

Просмотрена выборка 2,5–6,3 с с шагом 0,2 с, то есть первый шаг и продолжение более трёх циклов после возврата Run, в боковом/¾ studio и игровой камере при обоих native разрешениях. Для Hit использованы native полные кадры и более плотные вырезки 1,85–2,40 с. Первый шаг всех фаз дополнительно просмотрен сбоку и в ¾ на 2,55–3,10 с с шагом 0,05 с (800×600). Схемы выборки лежат в `evidence/sampling.json` и `evidence/first_stride_sampling.json`. Увеличенные вырезки не являются доказательством читаемости на native масштабе.

В просмотренных studio кадрах не обнаружил нового грубого провала в пол, разрыва сустава, разворота или повторения затянутой растяжки корпуса с задними лапами далеко сзади. Опоры выглядят согласованными в выбранных позах; мелкое скольжение, короткий snap и субъективное ощущение веса между ними остаются предметом ручного 1× ревью. На игровой камере нижние лапы частично скрыты тенью и не позволяют визуально сертифицировать каждый контакт.

| Фаза | Краткий вердикт | Чистые 800×600, 1× | Чистые 1280×720, 1× |
|---|---|---|---|
{table}

## Hit без подписи состояния и маркера

На native 800×600 верхний силуэт различим, но короткая реакция головы/шеи/плеч мала относительно игрового кадра. Остановка и последующий сбор читаются увереннее самого импульса. На 1280×720 контур немного легче рассмотреть, но это не даёт основания объявлять Hit уверенно узнаваемым на 1×. Для всех шести фаз статус узнаваемости: **не подтверждён этим методом**. Реакция не усиливалась автоматически.

В review-копиях закрыт только технический заголовок в прямоугольнике x8/y8/w360/h48. Размер кадра, камера и положение субъекта в кадре не изменены; нет изменения яркости/цвета, glow, outline, маркера события, новых промежуточных кадров или изменения скорости. Исходники с заголовком доступны через ссылки provenance. Сам Feral и арена не ретушировались.

## Оставшиеся видимые ограничения

| Случай | Клипы / таймкод | Наблюдение и действие |
|---|---|---|
| Все фазы, обе игровые дорожки, особенно 800×600 | `phase_*_arena*_unlabeled.mp4`, 1,98–2,24 с | Короткий импульс слаб в игровом масштабе. Нормальная узнаваемость Hit не подтверждена; амплитуда сохранена. |
| Все фазы, обе игровые дорожки | 2,60–3,10 с; тёмные лапы также в последующем беге | Контакт тонких лап теряется на тёмном полу/в собственной тени. Studio позволяет оценивать позы лучше; численные контакты отдельно. |
| Все фазы, только исходная дорожка | `phase_*_arena_*_unlabeled.mp4`, около 4,3–5,1 с | Дерево частично перекрывает тело. Арена не менялась; отдельная открытая дорожка даёт непрерывный обзор последующих циклов. |

Это не список подтверждённых новых дефектов механики. Конкретного нового дефекта, который оправдывал бы изменение одобренного перехода, в выборке не выявлено.

## Компактный reel

[Игровая камера, открытая дорожка, все шесть фаз, 800×600, 27,6 с, чистый 1×](../../assets/models/feral_final_review/review/{b['reel']['file']}). [Исходная дорожка для сравнения читаемости](../../assets/models/feral_final_review/review/{a['reel']['file']}).

Порядок .02 → .18 → .36 → .54 → .72 → .90. Внутри эпизода — непрерывные 1,5–6,1 с исходной записи; монтажные стыки только между фазами. После первого шага остаётся больше трёх полных циклов исходного Run. Скорость 1×, 60 fps, без подписей состояния/маркеров. Полные одиночные клипы идут по 6,5 с.

| Фаза | Эпизод reel, с | Слабый импульс: интервал для ручного ревью, с | Видимость лап первого шага, с |
|---|---:|---:|---:|
{reelmap}

Интервалы наблюдений ориентировочные; исходные события в разных записях отличаются на 1/60 с. Точная фаза и время находятся в manifests.

## Выполненные проверки — отдельно от визуальных выводов

Свежий фокусный запуск `./run_tests.sh res://tests/feral_run_recovery_test.tscn`: **98 checks / 0 failures**. Шесть фаз при 60/120 Гц, неизменность Hit до восстановления, единая фаза корпуса/таза, своевременное снятие опор, суставные связи, CPU skinning стоп и минимум три цикла после возврата исходному Run.

- Зафиксированные численные контакты: дрейф опоры ≤ {summary['max_locked_drift_m']*1000:.6f} мм; удержаний вне stance — {summary['stale_lock_frames']}; минимальная высота проверенной деформированной стопы +{summary['min_skinned_sole_y_m']*1000:.3f} мм.
- После передачи исходному Run проверено минимум {summary['min_unmodified_run_cycles']:.3f} цикла. Это численный результат на плоском полу, не визуальное подтверждение игровой камеры или любого рельефа.
- Новый полный запуск `./run_all_tests.sh`: **{reg}**. Полный лог сохранён в этой папке; отдельно перечисленные выше числа не заменяют просмотр видео.
- Native metadata и полное декодирование: **72 видео PASS** (48 чистых клипов, два reel, 22 новых исходных capture). Никакого production performance вывода из fixed-fps захватов не делается; штатный Enemy Load относится к прежним production-противникам.
- Страница ревью: синтаксис JavaScript, локальные ссылки и offline-переключение всех 48 клипов/двух reel проверены; реальная работа UI браузера этим не подтверждается.
- Сохранность: **{len(base)} ранее существовавших файлов**, changed=0, missing=0, включая контрольный кандидат, старые записи, источники и Blender backups. `run_all_tests.sh` тоже сохранён в начальном для этого прохода виде.

[Страница ревью и прямые ссылки](../../assets/models/feral_final_review/review/index.html) · [Численные результаты](../../assets/models/feral_final_review/review/test_results.json) · [Сохранность](../../assets/models/feral_final_review/review/preservation_audit.json).

Production, AI, combat, баланс и прочие игровые объекты не изменялись. Исходный Run, модель, пропорции, материал и реакция сохранены. Нет commit/push. Остановлено для финального визуального одобрения; интеграция не выполняется.
'''
report=re.sub(r'\]\(\.\./\.\./([^)]*)\)', lambda m: '](<' + str(ROOT/m[1]) + '>)', report)
(ROOT/'docs/reports/D13-B2-FINAL-HIT-RUN-VISUAL-REVIEW.md').write_text(report)
htmlrows=''.join(f'<tr><th>{r["phase"]:.2f}</th><td>{r["first_stride"]}<br>{r["subsequent_cycles"]}</td><td>{links(r["phase"],"800x600",False)}</td><td>{links(r["phase"],"1280x720",False)}</td></tr>' for r in findings['phases'])
page='''<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>PURRITUAL · Final Hit → Run review</title>
<style>:root{color-scheme:dark;background:#131820;color:#e1e7ef;font-family:system-ui}*{box-sizing:border-box}body{max-width:1370px;margin:auto;padding:28px}h1{font-size:28px}h2{margin-top:34px;font-size:21px}p{max-width:1000px;line-height:1.55;color:#bac7d6}a{color:#bfd5ef}button,select{font:inherit;padding:8px;background:#263447;color:#e1eaf5;border:1px solid #60758d;border-radius:5px;cursor:pointer}.controls{display:flex;gap:9px;align-items:center;flex-wrap:wrap;margin:16px 0}video{display:block;width:100%;max-width:1280px;background:#080b10}.native800{max-width:800px}.note{border-left:3px solid #a39a7b;padding-left:16px}td,th{padding:12px;border-bottom:1px solid #394858;text-align:left;vertical-align:top}table{width:100%;border-collapse:collapse;font-size:14px}.small{font-size:13px}</style>
<p class="small">PURRITUAL · D13-B2 · КАНДИДАТ .18 СОХРАНЁН · ОЖИДАЕТ ФИНАЛЬНОГО ВИЗУАЛЬНОГО ОДОБРЕНИЯ</p><h1>Hit → Run: шесть фаз и игровая читаемость</h1>
<p class="note"><strong>Выводы ассистента — только покадровые.</strong> Непрерывный просмотр на 1× не воспринимался. Численные PASS не подтверждают визуальное качество. В studio в просмотренных кадрах нет нового грубого срыва восстановления; узнаваемость короткого Hit в игровом масштабе, особенно 800×600, остаётся неподтверждённой.</p>
<p>Модель, Ash, исходный Run и контроллер кандидата не менялись. На исходной дорожке дерево перекрывает тело около 4,3–5,1 с. Дополнительная открытая дорожка меняет только положение dev-актёра, сохраняя настоящую игровую камеру, арену, свет и игрока для масштаба. Разные дорожки показывают разные места существующего светового поля.</p>
<div class="controls"><a href="#clips">Полные чистые клипы</a><a href="#reel">Reel 800×600</a><a href="#verdicts">По фазам</a><a href="#issues">Оставшиеся ограничения</a><a href="../../../../docs/reports/D13-B2-FINAL-HIT-RUN-VISUAL-REVIEW.md">Отчёт</a></div>
<h2 id="clips">Сначала чистый 1× без подписи состояния и маркера</h2><div class="controls"><select id="phase"><option value="0.02">Фаза .02</option><option value="0.18" selected>Фаза .18 · контроль</option><option value="0.36">Фаза .36</option><option value="0.54">Фаза .54</option><option value="0.72">Фаза .72</option><option value="0.9">Фаза .90</option></select><select id="view"><option value="arena">Игровая камера · исходная дорожка</option><option value="arena_clear">Игровая камера · открытая дорожка</option><option value="side">Studio · сбоку</option><option value="threequarter">Studio · ¾</option></select><select id="res"><option>800x600</option><option>1280x720</option></select><select id="speed"><option value="1">1× · нормальная</option><option value="0.5">0,5× · для разбора после 1×</option></select></div>
<div class="controls"><button id="start">Проиграть с начала</button><button id="stride">Первый шаг · с 2,5 с</button><a id="mainLink">Чистый native MP4</a><a id="sourceLink">Исходная запись с техническим заголовком</a></div><div id="stage" class="native800"><video id="main" controls loop playsinline preload="metadata"></video></div>
<p class="small">6,5 с на фазу. В review-копии скрыт только технический заголовок x8/y8/w360/h48; кадр не обрезан и не масштабирован. Цвет, яркость, материал, камера и субъект не корректировались. Нет event cue, новых промежуточных кадров или замедления в файле.</p>
<h2 id="reel">Компактный reel · шесть фаз · native 800×600</h2><div class="controls"><select id="lane"><option value="clear">Открытая дорожка · непрерывный обзор циклов</option><option value="original">Исходная дорожка · с существующим деревом</option></select><a id="reelLink">Чистый reel MP4</a></div><div class="native800"><video id="reelVideo" controls loop playsinline preload="metadata"></video></div><p>27,6 с, 60 fps, нормальная скорость. .02 → .18 → .36 → .54 → .72 → .90; по 4,6 с на эпизод. Монтаж только между фазами. Первый шаг и более трёх полных циклов после него сохранены. Внутри видео нет подписей фазы/состояния и маркеров.</p>
<h2 id="verdicts">Предварительные вердикты по кадрам и прямые MP4</h2><p>Для всех фаз: игровой силуэт виден, но остановка выражена увереннее короткого импульса. На 1280×720 контур легче рассмотреть; узнаваемость Hit на 1× этим методом не подтверждена. Реакция не усилена автоматически.</p><table><tr><th>Фаза</th><th>Покадровый вывод</th><th>800×600 · 1×</th><th>1280×720 · 1×</th></tr>ROWS</table>
<h2 id="issues">Оставшиеся видимые ограничения</h2><table><tr><th>Где / когда в полных клипах</th><th>Что осталось</th></tr><tr><td>Все фазы · игровые камеры · 1,98–2,24 с</td><td>Короткий импульс слаб в масштабе кадра; уверенное распознавание Hit без подсказок на 1× не установлено.</td></tr><tr><td>Все фазы · игровые камеры · 2,60–3,10 с и далее</td><td>Тонкие нижние лапы частично исчезают в тени/тёмном полу. Из этого ракурса не виден каждый контакт.</td></tr><tr><td>Все фазы · исходная дорожка · около 4,3–5,1 с</td><td>Существующее дерево частично закрывает тело. Арена сохранена; открытая дорожка добавлена отдельно.</td></tr></table>
<p>Нового конкретного дефекта механики в выборке кадров не обнаружено. Это не исключает короткий snap или скольжение между выбранными кадрами и не заменяет оценку веса в нормальном воспроизведении.</p>
<h2>Выполненные проверки — отдельно от визуального решения</h2><p>Focused: 98/98 PASS. Новый полный прогон: REGRESSION. 48 native чистых клипов, два reel и 22 новых исходных capture — полный decode/metadata PASS. SOURCECOUNT прежних файлов сохранены без изменений. Старый общий эпизод с подписью .18 фактически использовал .156; здесь он заменён точной одиночной .18 без изменения кандидата.</p>
<div class="controls"><a href="visual_findings.json">Визуальные наблюдения</a><a href="test_results.json">Численные проверки</a><a href="focused.log">Focused log</a><a href="regression.log">Полная регрессия</a><a href="media_validation.json">Видео</a><a href="preservation_audit.json">Сохранность</a><a href="candidate_control.json">Контрольный кандидат</a><a href="review_clips.json">Provenance исходных ракурсов</a><a href="clear_review_clips.json">Provenance открытой дорожки</a><a href="evidence/sampling.json">Схема покадровой выборки</a></div><p class="small">Development-only. Production, AI, combat, баланс и прочие игровые объекты сохранены. Нет commit/push. Интеграция не выполняется; остановлено для финального визуального одобрения.</p>
<script>
const clips=CLIP_DATA;const reels=REEL_DATA;const $=id=>document.getElementById(id);
function seek(v,t,play=false){const f=()=>{v.currentTime=Math.min(t,Math.max(0,(v.duration||t+1)-.02));if(play)v.play().catch(()=>{});};if(v.readyState>=1)f();else v.addEventListener('loadedmetadata',f,{once:true});}
function source(v,name,keep){if(v.getAttribute('src')===name)return;const t=keep?v.currentTime:0,play=!v.paused;v.pause();v.src=name;seek(v,t,play);v.playbackRate=Number($('speed').value);}
function refresh(keep=true){const row=clips.find(r=>Math.abs(r.phase-Number($('phase').value))<1e-6&&r.view===$('view').value&&r.resolution===$('res').value);source($('main'),row.file,keep);$('mainLink').href=row.file;$('sourceLink').href=row.source_href;$('stage').classList.toggle('native800',$('res').value==='800x600');const reel=reels[$('lane').value];source($('reelVideo'),reel,keep);$('reelLink').href=reel;}
$('phase').onchange=()=>refresh(false);for(const id of ['view','res','lane'])$(id).onchange=()=>refresh();$('speed').onchange=()=>{for(const id of ['main','reelVideo'])$(id).playbackRate=Number($('speed').value);};$('start').onclick=()=>seek($('main'),0,true);$('stride').onclick=()=>seek($('main'),2.5,true);refresh(false);
</script></html>'''.replace('ROWS',htmlrows).replace('REGRESSION',reg).replace('SOURCECOUNT',str(len(base))).replace('CLIP_DATA',json.dumps(clips,ensure_ascii=False)).replace('REEL_DATA',json.dumps({'clear':b['reel']['file'],'original':a['reel']['file']}))
(OUT/'index.html').write_text(page)
class Links(HTMLParser):
 def __init__(self):super().__init__();self.links=[]
 def handle_starttag(self,tag,attrs):self.links.extend(v for k,v in attrs if k in ['src','href'] and v and not v.startswith(('#','https:','http:')))
l=Links();l.feed(page);assert all((OUT/name).exists() for name in l.links)
with tempfile.TemporaryDirectory() as tmp:
 js=Path(tmp)/'review.js';js.write_text(page.split('<script>')[1].split('</script>')[0]);subprocess.run(['node','--check',str(js)],check=True)
subprocess.run(['node',str(ROOT/'tools/check_feral_final_review.js')],check=True)
(OUT/'review_validation.json').write_text(json.dumps({'javascript_syntax':'PASS','static_links':'PASS','video_targets':48,'offline_control_smoke':'PASS','browser_ui_verified':False,'limitation':'Offline controls/targets only; local-file browser automation unavailable.'},indent=2))
print('FINAL_REVIEW_PACKAGE_OK',len(media),'decoded videos;',len(base),'protected files;',reg)
