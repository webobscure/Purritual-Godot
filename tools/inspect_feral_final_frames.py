"""Sampling evidence for explicitly frame-by-frame visual inspection; never a 1x motion claim."""
from pathlib import Path
import json,subprocess
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_final_review/review'
rows=json.loads((OUT/'review_clips.json').read_text())['clips']+json.loads((OUT/'clear_review_clips.json').read_text())['clips'];E=OUT/'evidence';E.mkdir(exist_ok=True)
for row in rows:
 name=Path(row['file']).stem
 source=OUT/row['file']
 filters='trim=start=2.5:end=6.5,setpts=PTS-STARTPTS,fps=5,scale=400:-2,pad=400:300:(ow-iw)/2:(oh-ih)/2,tile=5x4'
 if row['view'] in ['arena','arena_clear']:
  roi=('crop=320:110:190:180' if row['resolution']=='800x600' else 'crop=384:132:388:216') if row['view']=='arena_clear' else ('crop=320:110:190:300' if row['resolution']=='800x600' else 'crop=384:132:388:360')
  filters=f'trim=start=2.5:end=6.5,setpts=PTS-STARTPTS,fps=5,{roi},scale=400:138:flags=neighbor,tile=5x4'
 subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(source),'-vf',filters,'-frames:v','1',str(E/(name+'_cycles.jpg'))],check=True)
 if row['view'] in ['arena','arena_clear']:
  subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-ss','2.1','-i',str(source),'-frames:v','1',str(E/(name+'_native.png'))],check=True)
  roi=('crop=140:90:350:190' if row['resolution']=='800x600' else 'crop=168:108:580:228') if row['view']=='arena_clear' else ('crop=140:90:350:300' if row['resolution']=='800x600' else 'crop=168:108:580:360')
  filters=f'trim=start=1.85:end=2.45,setpts=PTS-STARTPTS,fps=20,{roi},scale=280:180:flags=neighbor,tile=6x2'
  subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(source),'-vf',filters,'-frames:v','1',str(E/(name+'_hit_magnified.jpg'))],check=True)
 print(name,flush=True)
(E/'sampling.json').write_text(json.dumps({'limitation':'Frame-by-frame inspection only; sheets do not establish normal-speed recognition. Arena crop sheets are magnified analysis aids; native full frames and native videos are retained.','cycle_sheet_times_s':[2.5+i*.2 for i in range(20)],'hit_sheet_times_s':[1.85+i*.05 for i in range(12)],'native_arena_frame_s':2.1,'clips':len(rows)},indent=2))
print('FRAME_EVIDENCE_DONE')
