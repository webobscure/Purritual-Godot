"""Capture ONLY the ten missing three-quarter phase views; freeze the approved candidate."""
from pathlib import Path
import subprocess,tempfile,re,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/models/feral_final_review/review'
GODOT='/Applications/Godot.app/Contents/MacOS/Godot'
control=json.loads((OUT/'candidate_control.json').read_text())
records=[]
with tempfile.TemporaryDirectory(prefix='feral-final-views-') as folder:
 temp=Path(folder)
 for name in ['assets','scripts','scenes','shaders','tests','.godot']:(temp/name).symlink_to(ROOT/name,target_is_directory=True)
 for resolution in ['800x600','1280x720']:
  width,height=map(int,resolution.split('x'))
  config=(ROOT/'project.godot').read_text()
  config=re.sub(r'viewport_width=\d+',f'viewport_width={width}',config)
  config=re.sub(r'viewport_height=\d+',f'viewport_height={height}',config)
  (temp/'project.godot').write_text(config)
  for phase in [.02,.36,.54,.72,.90]:
   for field,path in [('controller_sha256','scripts/dev/feral_run_recovery_view.gd'),('preview_sha256','scripts/dev/feral_run_recovery_preview.gd')]:assert hashlib.sha256((ROOT/path).read_bytes()).hexdigest()==control[field]
   name=f'phase_{round(phase*100):03d}_threequarter_{resolution}'
   target=OUT/(name+'_clean.mp4');movie=temp/(name+'.avi');log=OUT/(name+'.log')
   command=[GODOT,'--path',str(temp),'--scene','res://scenes/dev/feral_run_recovery_preview.tscn','--resolution',resolution,'--fixed-fps','60','--write-movie',str(movie),'--log-file',str(temp/'engine.log'),'--','--revision=fixed','--view=threequarter','--gait=run','--sequence=single',f'--phase={phase}']
   print(name,flush=True)
   with log.open('w') as f:subprocess.run(command,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=240)
   text=log.read_text();assert not re.search('ERROR|WARNING',text),text
   event=re.search(r'RECOVERY_EVENT t=(\S+) actual_entry_phase=(\S+)',text);assert event and abs(float(event[2])-phase)<1e-6
   subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(movie),'-an','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',str(target)],check=True)
   movie.unlink()
   records.append({'phase':phase,'resolution':resolution,'view':'threequarter','file':target.name,'actual_phase':float(event[2]),'event_process_time':float(event[1]),'command':command,**{k:control[k] for k in ['controller_sha256','preview_sha256']}})
(OUT/'new_capture_manifest.json').write_text(json.dumps(records,indent=2));print('MISSING_VIEWS_CAPTURED',len(records))
