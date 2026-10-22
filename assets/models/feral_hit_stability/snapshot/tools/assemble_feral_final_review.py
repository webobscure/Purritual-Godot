"""Reuse frozen recordings, fill missing views, and create uncued normal-speed review clips."""
from pathlib import Path
import json,hashlib,subprocess
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/models/feral_final_review/review'
OLD=ROOT/'assets/models/feral_run_recovery/review'
PHASES=[.02,.18,.36,.54,.72,.90]
new=json.loads((OUT/'new_capture_manifest.json').read_text())
events={r['name']:r['events'] for r in json.loads((OLD/'capture_events.json').read_text())}
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def encode(source,target,filters):
 subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(source),'-an','-vf',filters,'-c:v','libx264','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(target)],check=True)
records=[]
for res in ['800x600','1280x720']:
 for view in ['side','threequarter','arena']:
  for i,phase in enumerate(PHASES):
   start=0
   if phase==.18:
    source=OLD/f'single_run_fixed_{view}_{res}_clean.mp4'
    event=events[f'single_run_fixed_{view}_{res}'][0]
   elif view=='threequarter':
    row=next(r for r in new if r['resolution']==res and r['phase']==phase)
    source=OUT/row['file'];event=[str(row['event_process_time']),str(row['actual_phase'])]
   else:
    source=OLD/f'phases_run_fixed_{view}_{res}_clean.mp4';start=i*390
    event=events[f'phases_run_fixed_{view}_{res}'][i]
   assert abs(float(event[1])-phase)<1e-6,(source,phase,event)
   target=OUT/f'phase_{round(phase*100):03d}_{view}_{res}_unlabeled.mp4'
   print(target.name,flush=True)
   encode(source,target,f'trim=start_frame={start}:end_frame={start+390},setpts=PTS-STARTPTS,drawbox=x=8:y=8:w=360:h=48:color=black:t=fill')
   records.append({'phase':phase,'actual_entry_phase':float(event[1]),'view':view,'resolution':res,'file':target.name,'source':str(source.relative_to(ROOT)),'source_sha256':sha(source),'start_frame':start,'end_frame':start+390,'event_video_local_s':float(event[0])-1/60,'ui_mask':'technical caption rectangle x8/y8/w360/h48 only; no scaling, no scene or subject adjustment','sha256':sha(target)})
# Keep >3 complete original Run cycles after the first recovery stride in each episode.
inputs=[];filters=[]
for i,phase in enumerate(PHASES):
 row=next(r for r in records if r['phase']==phase and r['view']=='arena' and r['resolution']=='800x600')
 inputs+=['-i',str(OUT/row['file'])]
 filters.append(f'[{i}:v]trim=start_frame=90:end_frame=366,setpts=PTS-STARTPTS[v{i}]')
filters.append(''.join(f'[v{i}]' for i in range(6))+'concat=n=6:v=1:a=0[out]')
reel=OUT/'arena_all_six_800x600_unlabeled_reel.mp4'
subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y',*inputs,'-filter_complex',';'.join(filters),'-map','[out]','-an','-c:v','libx264','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(reel)],check=True)
(OUT/'review_clips.json').write_text(json.dumps({'clips':records,'reel':{'file':reel.name,'resolution':'800x600','fps':60,'duration_s':27.6,'phases':PHASES,'episode_duration_s':4.6,'source_local_range_s':[1.5,6.1],'cuts_only':True,'event_marker':False,'state_caption':False,'sha256':sha(reel)}},indent=2))
print('REVIEW_ASSEMBLED',len(records),'uncued clips and 27.6 s reel')
