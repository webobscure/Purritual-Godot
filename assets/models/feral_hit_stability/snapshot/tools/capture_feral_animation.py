"""Record actual Godot rendered motion at native 720p and 800x600.
A temporary project file sets viewport dimensions BEFORE MovieWriter startup.
Production project.godot is never edited. Directory symlinks reuse its imported assets.
Run: python3 tools/capture_feral_animation.py [--quick] [--mode studio|arena|gameplay]
"""
import argparse,json,os,pathlib,re,subprocess,tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_animation/review'
GODOT=os.environ.get('GODOT','/Applications/Godot.app/Contents/MacOS/Godot')
p=argparse.ArgumentParser();p.add_argument('--quick',action='store_true');p.add_argument('--mode',choices=['studio','arena','gameplay','side']);p.add_argument('--clip',choices=['idle','walk','run','attack','hit','death','reel']);args=p.parse_args()
clips={'idle':4,'walk':4.8,'run':2.8,'attack':2.1,'hit':1.2,'death':3.0}
records=json.loads((OUT/'captures.json').read_text()) if (OUT/'captures.json').exists() and not args.quick else []
with tempfile.TemporaryDirectory(prefix='purritual-d13b-capture-') as td:
    temp=pathlib.Path(td)
    for folder in ['assets','scenes','scripts','shaders','tests','.godot']:(temp/folder).symlink_to(ROOT/folder,target_is_directory=True)
    for width,height in ([(1280,720)] if args.quick else [(1280,720),(800,600)]):
        text=(ROOT/'project.godot').read_text()
        text=re.sub(r'viewport_width=\d+',f'viewport_width={width}',text);text=re.sub(r'viewport_height=\d+',f'viewport_height={height}',text)
        (temp/'project.godot').write_text(text)
        jobs=[('studio',c,d) for c,d in clips.items()]+[('arena','reel',19.2),('gameplay','reel',19.2),('side','reel',19.2)]
        if args.mode:jobs=[j for j in jobs if j[0]==args.mode]
        if args.clip:jobs=[j for j in jobs if j[1]==args.clip]
        if args.quick:jobs=[('studio','run',1.4)]
        for mode,clip,seconds in jobs:
            name=f'{mode}_{clip}_{width}x{height}';avi=temp/(name+'.avi');mp4=OUT/(name+'.mp4');log=OUT/(name+'.log')
            cmd=[GODOT,'--path',str(temp),'--scene','res://scenes/dev/feral_animation_preview.tscn','--resolution',f'{width}x{height}','--fixed-fps','30','--write-movie',str(avi),'--log-file',str(temp/'engine.log'),'--',f'--mode={"studio" if mode=="side" else mode}',f'--clip={clip}',f'--view={"side" if mode=="side" else "three_quarter"}',f'--seconds={seconds}']
            print('CAPTURE',name,flush=True)
            with log.open('w') as f:subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,check=True)
            if re.search(r'ERROR|WARNING',log.read_text()):raise RuntimeError(f'Engine errors in {log}')
            subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(avi),'-an','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',str(mp4)],check=True)
            probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,nb_frames,r_frame_rate','-of','json',str(mp4)]))['streams'][0]
            assert (probe['width'],probe['height'])==(width,height),probe
            records=[record for record in records if record['file']!=mp4.name]
            records.append({'file':mp4.name,**probe});avi.unlink()
            (OUT/('captures_quick.json' if args.quick else 'captures.json')).write_text(json.dumps(records,indent=2))
print('CAPTURES_OK',len(records))
