"""Native Godot captures and separate live, non-MovieWriter benchmarks for D13-B2."""
import argparse,pathlib,subprocess,tempfile,json,re,os
ROOT=pathlib.Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_readability/review';GODOT=os.environ.get('GODOT','/Applications/Godot.app/Contents/MacOS/Godot')
p=argparse.ArgumentParser();p.add_argument('action',choices=['quick','capture','benchmark']);p.add_argument('--mode');p.add_argument('--count',type=int);args=p.parse_args()
with tempfile.TemporaryDirectory(prefix='purritual-d13b2-') as folder:
 temp=pathlib.Path(folder)
 for directory in ['assets','scripts','scenes','shaders','tests','.godot']:(temp/directory).symlink_to(ROOT/directory,target_is_directory=True)
 records=[]
 for w,h in ([(800,600)] if args.action=='quick' else [(1280,720),(800,600)]):
  text=(ROOT/'project.godot').read_text();text=re.sub(r'viewport_width=\d+',f'viewport_width={w}',text);text=re.sub(r'viewport_height=\d+',f'viewport_height={h}',text);(temp/'project.godot').write_text(text)
  if args.action=='benchmark':
   jobs=[(n,'ash',frozen) for n in [0,8,30,60] for frozen in ([False] if n==0 else [True,False])]+[(30,'crowd',False),(60,'crowd',False)]
   if args.count is not None:jobs=[job for job in jobs if job[0]==args.count]
   for count,variant,frozen in jobs:
    name=f'bench_{variant}_{count}_{"frozen" if frozen else "animated"}_{w}x{h}';out=OUT/(name+'.json');log=OUT/(name+'.log')
    command=[GODOT,'--path',str(temp),'--scene','res://scenes/dev/feral_readability_preview.tscn','--resolution',f'{w}x{h}','--log-file',str(temp/'engine.log'),'--','--mode=benchmark',f'--variant={variant}',f'--count={count}',f'--bench-out={out}']+(['--frozen'] if frozen else [])
    print(name,flush=True)
    with log.open('w') as f:subprocess.run(command,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=45)
    assert out.exists(),log.read_text()
    if re.search('ERROR|WARNING',log.read_text()):raise RuntimeError(log.read_text())
   continue
  jobs=[('crowd',v,'run',18) for v in ['current','slate','ash','crowd']]+[('transitions','ash','run',10),('hit','ash','run',9),('clips','ash','run',16.3)]+[('death','ash',c,3.8) for c in ['idle','walk','run','attack','hit']]
  if args.mode:jobs=[j for j in jobs if j[0]==args.mode]
  if args.action=='quick':jobs=[('crowd',v,'run',2) for v in ['current','slate','ash']]
  for mode,variant,death,seconds in jobs:
   name=f'{mode}_{variant}'+('_from_'+death if mode=='death' else '')+f'_{w}x{h}';avi=temp/(name+'.avi');out=OUT/(name+'.mp4');log=OUT/(name+'.log')
   command=[GODOT,'--path',str(temp),'--scene','res://scenes/dev/feral_readability_preview.tscn','--resolution',f'{w}x{h}','--fixed-fps','30','--write-movie',str(avi),'--log-file',str(temp/'engine.log'),'--',f'--mode={mode}',f'--variant={variant}',f'--death-from={death}',f'--seconds={seconds}']
   print(name,flush=True)
   with log.open('w') as f:subprocess.run(command,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=120)
   if re.search('ERROR|WARNING',log.read_text()):raise RuntimeError(log.read_text())
   subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(avi),'-an','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',str(out)],check=True)
   data=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,nb_frames,r_frame_rate','-of','json',str(out)]))['streams'][0]
   assert (data['width'],data['height'])==(w,h),data
   records.append({'file':out.name,**data});avi.unlink()
 (OUT/('capture_'+args.action+'.json')).write_text(json.dumps(records,indent=2))
print('REVIEW_OK',args.action)
