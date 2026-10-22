"""Native 60 fps clean motion plus event-marked normal and half-speed review copies."""
import pathlib, tempfile, subprocess, os, re, json, argparse, hashlib
ROOT=pathlib.Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_run_recovery/review'
GODOT=os.environ.get('GODOT','/Applications/Godot.app/Contents/MacOS/Godot')
p=argparse.ArgumentParser();p.add_argument('--quick',action='store_true');args=p.parse_args()
jobs=[]
for resolution in ['800x600','1280x720']:
 for view in ['side','threequarter','arena','grid']:
  for revision in ['control','fixed']:jobs.append((resolution,view,'run',revision,'single',.08))
 jobs.append((resolution,'overview','run','fixed','single',.08))
 for revision in ['raw_run','no_search','no_holds','neither']:jobs.append((resolution,'side','run',revision,'single',.08))
 for view in ['side','arena']:jobs.append((resolution,view,'run','fixed','phases',.08))
if args.quick:jobs=[('800x600','side','run','fixed','single',.08),('800x600','grid','run','fixed','single',.08)]
records=[]
with tempfile.TemporaryDirectory(prefix='purritual-hit-') as folder:
 temp=pathlib.Path(folder)
 for directory in ['assets','scripts','scenes','shaders','tests','.godot']:(temp/directory).symlink_to(ROOT/directory,target_is_directory=True)
 for resolution,view,gait,revision,sequence,entry in jobs:
  width,height=map(int,resolution.split('x'))
  config=(ROOT/'project.godot').read_text();config=re.sub(r'viewport_width=\d+',f'viewport_width={width}',config);config=re.sub(r'viewport_height=\d+',f'viewport_height={height}',config);(temp/'project.godot').write_text(config)
  name=('quick_' if args.quick else '')+f'{sequence}_{gait}_{revision}_{view}_{resolution}'
  movie=temp/(name+'.avi');clean=OUT/(name+'_clean.mp4');log=OUT/(name+'.log')
  print(name,flush=True)
  command=[GODOT,'--path',str(temp),'--scene','res://scenes/dev/feral_run_recovery_preview.tscn','--resolution',resolution,'--fixed-fps','60','--write-movie',str(movie),'--log-file',str(temp/'engine.log'),'--',f'--revision={revision}',f'--view={view}',f'--gait={gait}',f'--sequence={sequence}',f'--entry={entry}']
  with log.open('w') as f:subprocess.run(command,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=600)
  assert not re.search('ERROR|WARNING',log.read_text()),log.read_text()
  subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(movie),'-an','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',str(clean)],check=True);movie.unlink()
  probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,r_frame_rate,nb_frames:format=duration','-of','json',str(clean)]))
  assert (probe['streams'][0]['width'],probe['streams'][0]['height'])==(width,height)
  events=[2.0+i*6.5 for i in range(6)] if sequence=='phases' else [] if revision=='raw_run' else [2.0]
  enable='+'.join(f'between(t,{e:.3f},{e+.10:.3f})' for e in events) or '0'
  marker=f"drawbox=x=iw/2-25:y=ih-18:w=50:h=6:color=0xd5d9df:t=fill:enable='{enable}'"
  for kind in ['marked','slow']:
   target=OUT/(name+'_'+kind+'.mp4');filters=marker+(',setpts=2*PTS' if kind=='slow' else '')
   subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(clean),'-an','-vf',filters,'-r','30' if kind=='slow' else '60','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',str(target)],check=True)
  records.append(dict(name=name,resolution=resolution,view=view,gait=gait,revision=revision,sequence=sequence,entry=entry,events=events,probe=probe,controller_sha256=hashlib.sha256((ROOT/'scripts/dev/feral_run_recovery_view.gd').read_bytes()).hexdigest(),preview_sha256=hashlib.sha256((ROOT/'scripts/dev/feral_run_recovery_preview.gd').read_bytes()).hexdigest()))
(OUT/('quick_manifest.json' if args.quick else 'capture_manifest.json')).write_text(json.dumps(records,indent=2));print('RECOVERY_CAPTURE_OK',len(records))
