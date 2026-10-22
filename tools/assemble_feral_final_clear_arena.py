"""Uncued supplementary actual-camera lane; original dark-floor records remain separate."""
from pathlib import Path
import json,hashlib,subprocess
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_final_review/review'
rows=json.loads((OUT/'clear_arena_manifest.json').read_text());records=[]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
for row in rows:
 phase=row['phase'];res=row['resolution'];source=OUT/row['file'];target=OUT/f'phase_{round(phase*100):03d}_arena_clear_{res}_unlabeled.mp4'
 assert abs(row['actual_phase']-phase)<1e-6
 subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(source),'-an','-vf','trim=end_frame=390,setpts=PTS-STARTPTS,drawbox=x=8:y=8:w=360:h=48:color=black:t=fill','-c:v','libx264','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(target)],check=True)
 records.append({'phase':phase,'actual_entry_phase':row['actual_phase'],'view':'arena_clear','resolution':res,'file':target.name,'source':str(source.relative_to(ROOT)),'source_sha256':sha(source),'start_frame':0,'end_frame':390,'event_video_local_s':row['event_process_time']-1/60,'lane_offset_z':-2.8,'lane_script_sha256':sha(ROOT/'scripts/dev/feral_final_review_preview.gd'),'ui_mask':'technical caption rectangle x8/y8/w360/h48 only; no scaling, no scene or subject adjustment','sha256':sha(target)})
 inputs=[]
filters=[];inputs=[]
for i,phase in enumerate([.02,.18,.36,.54,.72,.90]):
 row=next(r for r in records if r['phase']==phase and r['resolution']=='800x600')
 inputs+=['-i',str(OUT/row['file'])]
 filters.append(f'[{i}:v]trim=start_frame=90:end_frame=366,setpts=PTS-STARTPTS[v{i}]')
filters.append(''.join(f'[v{i}]' for i in range(6))+'concat=n=6:v=1:a=0[out]')
reel=OUT/'arena_clear_all_six_800x600_unlabeled_reel.mp4'
subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y',*inputs,'-filter_complex',';'.join(filters),'-map','[out]','-an','-c:v','libx264','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(reel)],check=True)
(OUT/'clear_review_clips.json').write_text(json.dumps({'clips':records,'reel':{'file':reel.name,'resolution':'800x600','fps':60,'duration_s':27.6,'phases':[.02,.18,.36,.54,.72,.90],'episode_duration_s':4.6,'source_local_range_s':[1.5,6.1],'event_marker':False,'state_caption':False,'sha256':sha(reel)}},indent=2))
print('CLEAR_REVIEW_ASSEMBLED',len(records))
