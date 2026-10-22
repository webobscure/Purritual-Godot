"""Offline motion review, media integrity and preservation evidence for focused Hit."""
import pathlib,json,hashlib,subprocess,shutil,re,tempfile,argparse
from html.parser import HTMLParser
ROOT=pathlib.Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_hit/review'
p=argparse.ArgumentParser();p.add_argument('--require-regression',action='store_true');p.add_argument('--log-dir',type=pathlib.Path,default=pathlib.Path('/tmp/feral_hit'));args=p.parse_args()
records=json.loads((OUT/'capture_manifest.json').read_text());assert len(records)==42
for key,path in [('controller_sha256','scripts/dev/feral_hit_view.gd'),('preview_sha256','scripts/dev/feral_hit_preview.gd')]:
 digest=hashlib.sha256((ROOT/path).read_bytes()).hexdigest();assert all(row[key]==digest for row in records),(key,'inconsistent render sources')
old=json.loads((OUT/'media_validation.json').read_text()) if (OUT/'media_validation.json').exists() else {'files':[]}
cache={row['file']:row for row in old['files']};media=[]
for record in records:
 log=OUT/(record['name']+'.log');assert not re.search('ERROR|WARNING',log.read_text()),log.name
 for kind in ['clean','marked','slow']:
  path=OUT/(record['name']+'_'+kind+'.mp4');digest=hashlib.sha256(path.read_bytes()).hexdigest()
  if path.name in cache and cache[path.name]['sha256']==digest:media.append(cache[path.name]);continue
  probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,r_frame_rate,nb_frames:format=duration','-of','json',str(path)]))
  width,height=map(int,record['resolution'].split('x'));assert (probe['streams'][0]['width'],probe['streams'][0]['height'])==(width,height)
  assert probe['streams'][0]['r_frame_rate']==('30/1' if kind=='slow' else '60/1')
  expected=float(record['probe']['format']['duration'])*(2 if kind=='slow' else 1)
  assert abs(float(probe['format']['duration'])-expected)<.07
  subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-i',str(path),'-f','null','-'],check=True)
  media.append(dict(file=path.name,sha256=digest,decode='PASS',**probe))
(OUT/'media_validation.json').write_text(json.dumps(dict(result='PASS',clean_captures=len(records),decoded_movies=len(media),files=media),indent=2))
baseline=json.loads((OUT/'safety_baseline.json').read_text());changed=[];missing=[]
for name,digest in baseline.items():
 path=ROOT/name
 if not path.exists():missing.append(name)
 elif hashlib.sha256(path.read_bytes()).hexdigest()!=digest:changed.append(name)
assert changed==['run_all_tests.sh'] and not missing,(changed,missing)
(OUT/'preservation_audit.json').write_text(json.dumps(dict(result='PASS',existing_files_checked=len(baseline),changed=changed,missing=missing,note='Only the test runner gained a focused Hit suite. Earlier B2 sources, review media, Blender backups and all production files retain their starting bytes.'),indent=2))
contacts=json.loads((OUT/'contact_measurements.json').read_text());assert contacts['checks']==110 and contacts['failures']==0
source=json.loads((OUT/'source_audit.json').read_text());assert source['result']=='PASS'
log=(args.log_dir/'full_regression.log').read_text();full=re.search(r'REGRESSION: (\d+) suites, (\d+) checks, (\d+) failed',log)
full_pass=bool(full and int(full[3])==0 and log.rstrip().endswith('RESULT: ALL PASS'))
if args.require_regression:assert full_pass
full_result=f"PASS — {full[1]} suites, {int(full[2]):,} checks, {full[3]} failures" if full_pass else 'FAIL' if full else 'RUNNING'
(OUT/'regression_summary.json').write_text(json.dumps(dict(result='PASS' if full_pass else 'FAIL' if full else 'RUNNING',suites=int(full[1]) if full else None,checks=int(full[2]) if full else None,failures=int(full[3]) if full else None,focused_checks=contacts['checks']),indent=2))
for name in ['focused.log','full_regression.log','source_audit.log','build.log','import.log','preview_smoke.log']:
 path=args.log_dir/name
 if path.exists() and path.resolve()!=(OUT/name).resolve():shutil.copy2(path,OUT/name)
# Posters are sampled from the final clean footage, without altering its lighting.
for rev in ['before','after']:
 subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-ss','2.10','-i',str(OUT/f'single_run_{rev}_side_800x600_clean.mp4'),'-frames:v','1',str(OUT/f'{rev}_poster.png')],check=True)
for row in records:
 if row['sequence']=='single' and row['revision'] in ['before','after']:
  subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-ss','2.10','-i',str(OUT/(row['name']+'_clean.mp4')),'-frames:v','1',str(OUT/(row['name']+'_poster.png'))],check=True)

page='''<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>PURRITUAL · focused Hit review</title>
<style>:root{color-scheme:dark;background:#11151b;color:#e0e5ed;font-family:system-ui,sans-serif}*{box-sizing:border-box}body{max-width:1360px;margin:auto;padding:28px}h1{font-size:28px}h2{font-size:20px;margin-top:36px}p{color:#bcc6d3;line-height:1.55;max-width:950px}a{color:#b9cfea}button,select{font:inherit;background:#222c38;color:#e3eaf3;border:1px solid #526276;border-radius:6px;padding:8px 12px;cursor:pointer}button[aria-pressed=true]{background:#435b74;border-color:#bacbe0}.controls,nav{display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin:16px 0}video{display:block;width:100%;max-width:1280px;background:#090c11;border:1px solid #364354}.native800{max-width:800px}.tag{font-size:12px;letter-spacing:2px;color:#9eb1c9}.note{font-size:14px}td,th{text-align:left;padding:9px 14px;border-bottom:1px solid #364354}table{border-collapse:collapse}footer{margin-top:36px;padding-top:18px;border-top:1px solid #364354}</style>
<div class="tag">PURRITUAL 3D · D13-B2 · FOCUSED HIT · AWAITING VISUAL APPROVAL</div>
<h1>Impact, support and return to movement</h1>
<p>Ash, the creature proportions and all previous B2 files are preserved. This separate development pass shortens the entry to 80 ms, adds coordinated upper-body recoil and a smaller settle, and uses a separate 240 ms recovery. Incoming support and gait phase guide paw placement and the resumed stride.</p>
<nav><a href="#compare">Before / after</a><a href="#phases">Other gait phases</a><a href="#analysis">Raw clip & entry experiment</a><a href="#travel">World travel</a><a href="../../../../docs/reports/D13-B2-FOCUSED-HIT-POLISH.md">Technical report</a></nav>
<h2 id="compare">Judge the clean reaction first</h2>
<p>No HIT state label or event flash appears in clean footage. Watch at normal speed before using the marked and slowed copies. Switch Before / After at the same time; the event occurs at 2.0 seconds. Before retains the original 0.22 s blend and 0.8 s interruption window. After reacts for 0.6 s, then blends back over 0.24 s.</p>
<div class="controls"><label>Capture <select id="resolution"><option>800x600</option><option>1280x720</option></select></label><select id="view"><option value="side">Side studio</option><option value="threequarter">Three-quarter studio</option><option value="arena">Actual arena camera</option></select><select id="gait"><option value="run">Run → reaction → run</option><option value="walk">Walk → reaction → walk</option></select></div>
<div class="controls"><button id="before">1 · Before</button><button id="after" aria-pressed="true">2 · After</button><select id="kind"><option value="clean">Clean · 1× · no event cue</option><option value="marked">Event marked · 1×</option><option value="slow">Event marked · 0.5×</option></select><button id="jump">Play from before impact</button><a id="mainLink">Open video</a></div>
<div id="mainStage" class="native800"><video id="main" controls loop playsinline preload="metadata" poster="after_poster.png"></video></div>
<p class="note">Marked copies add only a brief pale timeline pulse at the bottom of the frame. Slowed copies play captured motion at half speed: 60 fps source, 30 unique frames per playback second, with no generated in-between frames. Creature materials and scene lighting are unchanged.</p>
<h2 id="phases">Twelve interruption cases</h2>
<p>Six walk phases followed by six run phases: 0.02, 0.18, 0.36, 0.54, 0.72 and 0.90. Each 3-second episode includes approach, reaction and recovery; there is a deliberate cut between episodes. The event is 0.8 s into each episode. These use the selected camera, resolution and cue/speed above.</p>
<div class="controls" id="phaseButtons"></div><div id="phaseStage" class="native800"><video id="phaseVideo" controls loop playsinline preload="metadata"></video></div>
<h2 id="analysis">Entry blend experiment and raw clip comparison</h2>
<p>These native 1280×720 diagnostic clips separate source motion from blending. The 0.22 s entry attenuates the old raw reaction and also suppresses the revised early impulse. The in-motion experiments retain the same support controller while varying only entry duration. 80 ms is the proposed review candidate; recovery remains 240 ms.</p>
<div class="controls"><select id="experiment"><optgroup label="Moving run interruption"><option value="single_run_after">80 ms entry · candidate</option><option value="single_run_entry05">50 ms entry</option><option value="single_run_entry10">100 ms entry</option><option value="single_run_entry22">220 ms entry · control</option></optgroup><optgroup label="Raw clip / blend from neutral"><option value="raw_idle_old_raw">Old raw clip · no blend</option><option value="raw_idle_old_blend22">Old clip · 220 ms entry</option><option value="raw_idle_new_raw">Revised raw clip · no blend</option><option value="raw_idle_new_blend22">Revised clip · 220 ms entry</option><option value="raw_idle_new_blend05">Revised clip · 50 ms entry</option><option value="raw_idle_new_blend08">Revised clip · 80 ms entry</option><option value="raw_idle_new_blend10">Revised clip · 100 ms entry</option></optgroup></select><button id="experimentJump">Play from before event</button><a href="blend_diagnostic.json">Measured recoil samples</a></div>
<video id="experimentVideo" controls loop playsinline preload="metadata"></video>
<p class="note">Raw diagnostics start from neutral support and trigger at 0.6 s. Their full-body source clip is not the locomotion overlay: the reviewed runtime retains the incoming gait beneath upper-body tracks. Moving experiments trigger at 2.0 s.</p>
<h2 id="travel">Paw contact against world travel</h2><p>The studio camera stays fixed while the creature moves across the floor grid. The reaction occurs at 1.0 s. The creature continues out of the shot after recovery; inspect the contact around the event. This uses the selected native resolution and cue/speed.</p>
<div id="travelStage" class="native800"><video id="travelVideo" controls loop playsinline preload="metadata"></video></div>
<h2>Verification</h2><table><tr><th>Gate</th><th>Result</th></tr><tr><td>Focused checks</td><td>110 passed</td></tr><tr><td>Source mesh, weights, Ash and rig</td><td>Identical to preserved B2 source</td></tr><tr><td>Raw Hit skin audit</td><td>37 keyed frames passed</td></tr><tr><td>Native motion recordings</td><td>42 clean captures · 126 final video files</td></tr><tr><td>Full regression</td><td>REGRESSION_RESULT</td></tr></table>
<div class="controls"><a href="test_results.md">Tests and limitations</a><a href="contact_measurements.json">Contact / phase measurements</a><a href="source_audit.json">Source skin audit</a><a href="media_validation.json">Video integrity</a><a href="preservation_audit.json">Previous-file preservation</a><a href="../source/feral_hit_ash.blend">Focused Blender source</a><a href="../export/feral_hit_ash.glb">Focused Hit GLB</a><a href="../../../../scenes/dev/feral_hit_preview.tscn">Development scene</a></div>
<footer><p>Development-only. No production integration, commit or push. Flat-floor contact samples and source skin checks do not certify every terrain or self-intersection. The phase search is an unoptimized preview method. Judge recognizability and physical weight in clean normal-speed footage before approval.</p></footer>
<script>
const $=id=>document.getElementById(id);let revision='after';const tempo=()=>$('kind').value==='slow'?2:1;
function seek(video,t,play=false){let f=()=>{video.currentTime=Math.min(t,Math.max(0,(video.duration||t+1)-.04));if(play)video.play().catch(()=>{});};if(video.readyState>=1)f();else video.addEventListener('loadedmetadata',f,{once:true});}
function source(video,filename,keep=true,oldTempo=tempo()){if(video.getAttribute('src')===filename)return;let t=keep?video.currentTime/oldTempo:0,playing=!video.paused;video.pause();video.src=filename;seek(video,t*tempo(),playing);}
function refresh(keep=true,oldTempo=tempo()){let res=$('resolution').value,view=$('view').value,kind=$('kind').value;let base='single_'+$('gait').value+'_'+revision+'_'+view+'_'+res;let filename=base+'_'+kind+'.mp4';source($('main'),filename,keep,oldTempo);$('mainLink').href=filename;$('main').poster=base+'_poster.png';source($('phaseVideo'),'phases_run_after_'+view+'_'+res+'_'+kind+'.mp4',keep,oldTempo);source($('travelVideo'),'travel_run_after_side_'+res+'_'+kind+'.mp4',keep,oldTempo);source($('experimentVideo'),$('experiment').value+'_side_1280x720_'+kind+'.mp4',keep,oldTempo);['mainStage','phaseStage','travelStage'].forEach(k=>$(k).classList.toggle('native800',res==='800x600'));$('before').setAttribute('aria-pressed',revision==='before');$('after').setAttribute('aria-pressed',revision==='after');}
$('before').onclick=()=>{revision='before';refresh();};$('after').onclick=()=>{revision='after';refresh();};let previousTempo=1;$('kind').onchange=()=>{let old=previousTempo;previousTempo=tempo();refresh(true,old);};['resolution','view','gait'].forEach(k=>$(k).onchange=()=>refresh(false));$('experiment').onchange=()=>source($('experimentVideo'),$('experiment').value+'_side_1280x720_'+$('kind').value+'.mp4',false);$('jump').onclick=()=>seek($('main'),1.72*tempo(),true);$('experimentJump').onclick=()=>seek($('experimentVideo'),($('experiment').value.startsWith('raw')?.35:1.72)*tempo(),true);
let phases=[.02,.18,.36,.54,.72,.90];for(let i=0;i<12;i++){let b=document.createElement('button');b.textContent=(i<6?'Walk ':'Run ')+phases[i%6].toFixed(2);b.onclick=()=>seek($('phaseVideo'),(i*3+.52)*tempo(),true);$('phaseButtons').appendChild(b);}document.addEventListener('keydown',e=>{if(e.key==='1')$('before').click();if(e.key==='2')$('after').click();});refresh(false);
</script></html>'''.replace('REGRESSION_RESULT',full_result)
(OUT/'index.html').write_text(page)
class Links(HTMLParser):
 def __init__(self):super().__init__();self.links=[]
 def handle_starttag(self,tag,attrs):self.links.extend(v for k,v in attrs if k in ('href','src','poster') and v and not v.startswith(('#','http:','https:')))
links=Links();links.feed(page)
# Report is generated separately; require it when packaging the final result.
missing_links=[link for link in links.links if not (OUT/link).exists()]
with tempfile.TemporaryDirectory(prefix='hit-review-js-') as folder:
 script=pathlib.Path(folder)/'review.js';script.write_text(page.split('<script>')[1].split('</script>')[0]);subprocess.run(['node','--check',str(script)],check=True)
(OUT/'review_validation.json').write_text(json.dumps(dict(javascript_syntax='PASS',missing_static_links=missing_links,final_video_targets=len(media),browser_ui_verified=False,browser_limitation='Browser automation blocks local file URLs; interactive controls are verified only by offline source and target checks.'),indent=2))
if args.require_regression:assert not missing_links,missing_links
print('HIT_PACKAGE_OK',len(media),'decoded videos;',len(baseline),'earlier files checked;',full_result)
