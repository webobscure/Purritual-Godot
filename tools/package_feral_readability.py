"""Package the local D13-B2 motion review; never touches earlier review assets."""
import json, pathlib, subprocess, hashlib, math, statistics, shutil, tempfile
from html.parser import HTMLParser

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_readability/review'


def distribution(values):
    values = sorted(values)
    return dict(median=statistics.median(values), p95=values[math.ceil(.95 * len(values)) - 1], min=values[0], max=values[-1])


rows = []
for path in sorted(OUT.glob('bench_*.json')):
    data = json.loads(path.read_text())
    samples = data.pop('samples')
    rows.append(dict(file=path.name, **data, sample_count=len(samples), **{
        key: distribution([sample[key] for sample in samples]) for key in samples[0]
    }))
(OUT / 'benchmark_summary.json').write_text(json.dumps(dict(
    method='Live; 2 s warmup + 5 s sample; one successful run per case; no MovieWriter',
    gpu_timer_available=False, frame_intervals_display_limited=True, rows=rows), indent=2))

table = ['| Resolution | Count / mesh | Mode | Frame med / p95 ms | Pose + contacts med / p95 ms | Render CPU med / p95 ms | Calls | Primitives |',
         '|---|---|---|---:|---:|---:|---:|---:|']
for row in rows:
    pair = lambda key, scale=1: f"{row[key]['median'] / scale:.3f} / {row[key]['p95'] / scale:.3f}"
    resolution = '800×600' if '800.' in row['resolution'] else '1280×720'
    table.append(f"| {resolution} | {row['count']} / {row['variant']} | {'frozen' if row['frozen'] else 'animated'} | {pair('frame_ms')} | {pair('animation_contact_us',1000)} | {pair('render_cpu_ms')} | {int(row['draw_calls']['median'])} | {int(row['primitives']['median']):,} |")
(OUT / 'benchmark_results.md').write_text('# D13-B2 live measurements\n\nApple M4, Godot 4.7.2, Forward+, Metal, LOD0. 302 samples per case. Two seconds warmup and five seconds capture. These runs were separate from movie capture and regression tests.\n\nFrame intervals remain display-limited near 16.7 ms despite requesting disabled VSync; they do not establish uncapped capacity. GPU timestamps return zero and are unavailable. Render CPU is setup plus viewport CPU; neither is GPU skinning time. Baseline/frozen render CPU varies with scheduling, so subtracting it does not establish marginal graphics cost.\n\n' + '\n'.join(table) + '\n\nCounts include the unchanged arena and shadow passes. Pose + contacts is direct wall time around the actor advance loop, including AnimationPlayer and four-foot placement. Frozen controls skip that loop internally. See the JSON files for individual samples and separate render setup/viewport counters.\n')

# Native-sized stills complement the motion evidence. Material comparisons use the same frame.
for resolution in ['800x600', '1280x720']:
    for variant in ['current', 'slate', 'ash']:
        movie = OUT / f'crowd_{variant}_{resolution}.mp4'
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-ss', '4', '-i', str(movie), '-frames:v', '1', str(OUT / f'comparison_{variant}_{resolution}.png')], check=True)

media = []
for movie in sorted(OUT.glob('*.mp4')):
    probe = json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,nb_frames,r_frame_rate:format=duration','-of','json',str(movie)]))
    subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-i',str(movie),'-f','null','-'], check=True)
    media.append(dict(file=movie.name, **probe))
assert len(media) == 24, len(media)
(OUT / 'media_validation.json').write_text(json.dumps(dict(result='PASS', decoded_movies=len(media), files=media), indent=2))

baseline = json.loads((OUT / 'safety_baseline.json').read_text())
changed, missing = [], []
for filename, digest in baseline.items():
    path = ROOT / filename
    if not path.exists(): missing.append(filename)
    elif hashlib.sha256(path.read_bytes()).hexdigest() != digest: changed.append(filename)
assert changed == ['run_all_tests.sh'] and not missing, (changed, missing)
(OUT / 'preservation_audit.json').write_text(json.dumps(dict(result='PASS', existing_files_checked=len(baseline), changed=changed, missing=missing, note='Only the existing test runner changed, to register the isolated suite. Earlier sources, GLBs, reports, .blend1 files and gameplay files match the starting hashes.'), indent=2))

page = '''<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>PURRITUAL · D13-B2 motion review</title>
<style>
:root{color-scheme:dark;font-family:system-ui,sans-serif;background:#101318;color:#dfe3e9}*{box-sizing:border-box}body{margin:0;padding:28px;max-width:1380px;margin-inline:auto}h1{font-size:28px;margin:8px 0}h2{font-size:20px;margin-top:36px}p{max-width:900px;line-height:1.55;color:#b9c1cd}a{color:#b6cbeb}button,select{font:inherit;border:1px solid #566170;border-radius:6px;background:#222934;color:#e9edf4;padding:9px 14px;cursor:pointer}button[aria-pressed=true]{background:#455668;border-color:#b8c6d8}nav,.buttons{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin:18px 0}.tag{font-size:12px;letter-spacing:2px;color:#9cabbf}video{display:block;width:100%;max-width:1280px;background:#080a0e;border:1px solid #343b47}video[hidden]{display:none}.stage{width:100%;overflow:auto}.native800{max-width:800px}.note{font-size:14px}.stills{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}.stills img{width:100%;border:1px solid #343b47}figure{margin:0}figcaption{font-size:13px;color:#bcc6d4;padding:8px 0}table{border-collapse:collapse;font-size:14px}td,th{padding:10px;border-bottom:1px solid #343b47;text-align:left}footer{margin:40px 0;border-top:1px solid #343b47;padding-top:16px;color:#aab5c4}@media(max-width:600px){body{padding:15px}.stills{grid-template-columns:1fr}}
</style>
<div class="tag">PURRITUAL 3D · D13-B2 · AWAITING VISUAL APPROVAL</div>
<h1>The Feral — motion and floor readability</h1>
<p>The approved proportions and silhouette are preserved. Compare the original hide with two restrained cool pigments on the upper back, shoulders and head. The arena, lighting and gameplay camera are unchanged. All footage is captured from Godot; the eight actors follow scripted preview paths around the cultist.</p>
<nav><a href="#compare">Material comparison</a><a href="#motion">Transitions & clips</a><a href="#technical">Technical results</a><a href="../../../../../../docs/reports/D13-B2-FERAL-READABILITY-POLISH.md">Full report</a></nav>
<h2 id="compare">Start at 800 × 600</h2>
<p>Switch material during playback to compare the same moment. Ash gives the clearest upper-body separation in this preview; legs and underside remain dark. Slate is more conservative. Neither variant uses hide emission or a rim effect.</p>
<div class="buttons"><label>Native capture <select id="resolution"><option value="800x600">800 × 600</option><option value="1280x720">1280 × 720</option></select></label><button data-variant="current" aria-pressed="false">1 · Current</button><button data-variant="slate" aria-pressed="false">2 · Slate</button><button data-variant="ash" aria-pressed="true">3 · Ash</button><button id="atFour">Compare at 4 seconds</button></div>
<div id="compareStage" class="stage native800"><video id="current" controls loop playsinline preload="metadata" hidden></video><video id="slate" controls loop playsinline preload="metadata" hidden></video><video id="ash" controls loop playsinline preload="metadata"></video></div>
<p id="materialCaption" class="note"></p>
<div class="stills" id="stills"></div>
<h2 id="motion">Continuous motion review</h2>
<p>These videos retain the transition between states. The studio camera makes foot contact easier to inspect; use the arena comparison above to judge gameplay readability.</p>
<div class="buttons" id="motionButtons"><button data-motion="transitions">Idle → walk → run → attack → recovery</button><button data-motion="hit">Walk / run → hit → recovery</button><button data-motion="clips">All six clips</button><button data-motion="crowd_crowd">7,040-triangle crowd candidate</button></div>
<div class="buttons" id="deathButtons"><span>Interrupt to death:</span><button data-motion="death_idle">Idle</button><button data-motion="death_walk">Walk</button><button data-motion="death_run">Run</button><button data-motion="death_attack">Attack</button><button data-motion="death_hit">Hit</button></div>
<div id="motionStage" class="stage native800"><video id="motion" controls loop playsinline preload="metadata"></video></div>
<p id="motionCaption" class="note"></p>
<h2 id="technical">Measured prototype cost</h2>
<table><tr><th>Mesh</th><th>Triangles</th><th>Bones</th><th>Materials</th></tr><tr><td>Current / Slate / Ash</td><td>13,910</td><td>27</td><td>4</td></tr><tr><td>Crowd candidate</td><td>7,040</td><td>27</td><td>4</td></tr></table>
<p>In the live run-loop samples on this Apple M4, eight creatures used about 0.9 ms per frame for animation and foot placement; sixty used about 3.5 ms. The crowd candidate lowers geometry, with similar pose cost. Frame intervals stayed near 16.7 ms, apparently display-limited. GPU timestamps were unavailable. These measurements cover the isolated preview, without production AI, combat or physics.</p>
<div class="buttons"><a href="benchmark_results.md">All 18 live benchmark cases</a><a href="benchmark_summary.json">Raw timing summary</a><a href="test_results.md">Tests & limitations</a><a href="media_validation.json">Video validation</a><a href="preservation_audit.json">Source preservation</a></div>
<div class="buttons"><a href="../source/feral_d13b2.blend">Full Blender source</a><a href="../source/feral_d13b2_crowd.blend">Crowd Blender source</a><a href="../export/feral_ash.glb">Ash rig + six clips</a><a href="../export/feral_slate.glb">Slate rig + six clips</a><a href="../export/feral_current.glb">Current rig + six clips</a><a href="../export/feral_crowd.glb">Crowd rig + six clips</a><a href="../../../../../../scenes/dev/feral_readability_preview.tscn">Development scene</a></div>
<footer>Development-only prototype. No production integration, balance changes, commits or pushes. Visual approval is pending.</footer>
<script>
const videos=Object.fromEntries(['current','slate','ash'].map(k=>[k,document.getElementById(k)]));
const res=document.getElementById('resolution'), motion=document.getElementById('motion');let selected='ash',motionKey='transitions';
const captions={current:'Current: approved D13-B material, with the same B2 animation controller used by both comparisons.',slate:'Slate: narrow, restrained cool highlights. Upper pigment only; dark underside preserved.',ash:'Ash: broader desaturated upper highlights. Suggested for review; no emissive hide or rim effect.'};
function seek(video,time,play){const apply=()=>{video.currentTime=Math.min(time,Math.max(0,(video.duration||time+1)-.05));if(play)video.play().catch(()=>{});};if(video.readyState>=1)apply();else video.addEventListener('loadedmetadata',apply,{once:true});}
function selectVariant(next){const prior=videos[selected],time=prior.currentTime,playing=!prior.paused;prior.pause();selected=next;Object.entries(videos).forEach(([k,v])=>v.hidden=k!==next);seek(videos[next],time,playing);document.querySelectorAll('[data-variant]').forEach(b=>b.setAttribute('aria-pressed',b.dataset.variant===next));document.getElementById('materialCaption').textContent=captions[next];}
function motionFile(key){if(key.startsWith('death_'))return 'death_ash_from_'+key.slice(6);return key==='crowd_crowd'?key:key+'_ash';}
function setMotion(key){motionKey=key;motion.src=motionFile(key)+'_'+res.value+'.mp4';document.getElementById('motionCaption').textContent=key==='clips'?'Idle 0–4 s · walk 4–7.2 s · run 7.2–10 s · attack 10–12 s · hit 12–13.2 s · death 13.2–16.2 s':key==='transitions'?'Walk at 1 s · run at 3 s · attack at 5 s · recovery / idle at 6.8 s · walk again at 8 s':key==='hit'?'Walk → hit at 2 s → walk at 2.8 s · run at 4 s → hit at 6 s → run at 6.8 s':key==='crowd_crowd'?'Eight reduced-detail actors under the same arena lighting and camera.':key==='death_hit'?'Active hit interrupted at 0.28 s; death remains terminal.':'Incoming state interrupted at 0.75 s; continuous collapse and final settle.';document.querySelectorAll('[data-motion]').forEach(b=>b.setAttribute('aria-pressed',b.dataset.motion===key));}
function loadResolution(){const at=videos[selected].currentTime,playing=!videos[selected].paused;Object.entries(videos).forEach(([k,v])=>{v.pause();v.src='crowd_'+k+'_'+res.value+'.mp4';});seek(videos[selected],at,playing);['compareStage','motionStage'].forEach(k=>document.getElementById(k).classList.toggle('native800',res.value==='800x600'));document.getElementById('stills').innerHTML=['current','slate','ash'].map(k=>'<figure><a href="comparison_'+k+'_'+res.value+'.png"><img src="comparison_'+k+'_'+res.value+'.png" alt="'+k+' at 4 seconds"></a><figcaption>'+k.toUpperCase()+' · 4 seconds · open for native pixels</figcaption></figure>').join('');setMotion(motionKey);}
document.querySelectorAll('[data-variant]').forEach(b=>b.onclick=()=>selectVariant(b.dataset.variant));document.querySelectorAll('[data-motion]').forEach(b=>b.onclick=()=>setMotion(b.dataset.motion));document.getElementById('atFour').onclick=()=>{videos[selected].pause();seek(videos[selected],4,false);};res.onchange=loadResolution;document.addEventListener('keydown',e=>{if(['1','2','3'].includes(e.key))selectVariant(['current','slate','ash'][Number(e.key)-1]);});loadResolution();selectVariant('ash');
</script></html>'''
# review -> feral_readability -> models -> assets -> repository root
page = page.replace('../../../../../../', '../../../../')
(OUT / 'index.html').write_text(page)

class LocalLinks(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []

    def handle_starttag(self, tag, attrs):
        for key, value in attrs:
            if key in ('href', 'src') and value and not value.startswith(('#', 'http:', 'https:')):
                self.links.append(value)


links = LocalLinks()
links.feed(page)
assert all((OUT / link).exists() for link in links.links)
assert all((OUT / f'comparison_{variant}_{resolution}.png').exists()
           for variant in ['current', 'slate', 'ash'] for resolution in ['800x600', '1280x720'])
with tempfile.TemporaryDirectory(prefix='feral-review-syntax-') as folder:
    script = pathlib.Path(folder) / 'review.js'
    script.write_text(page.split('<script>')[1].split('</script>')[0])
    subprocess.run(['node', '--check', str(script)], check=True)
(OUT / 'review_validation.json').write_text(json.dumps(dict(
    javascript_syntax='PASS', static_local_links=len(links.links), missing_links=[],
    video_targets=len(media), comparison_image_targets=6, browser_ui_verified=False,
    browser_limitation='The browser automation tool rejects file:// URLs; offline validation does not certify UI interaction.'), indent=2))
for filename in ['focused_final.log','full_regression.log','validate_final.log','validate_crowd_final.log','import_final.log','build_final.log','capture_final.log']:
    source = pathlib.Path('/tmp/feral_d13b2') / filename
    if source.exists(): shutil.copy2(source, OUT / filename)
print('PACKAGE_OK', len(rows), 'benchmark cases;', len(media), 'decoded videos;', len(baseline), 'preserved-file checks')
