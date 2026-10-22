#!/usr/bin/env python3
"""Serial native captures OR windowed measurements; never both at once."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import subprocess
import tempfile
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_combat/review'
GODOT = '/Applications/Godot.app/Contents/MacOS/Godot'
SCENE = 'res://scenes/dev/feral_combat_preview.tscn'

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=['capture', 'benchmark'])
    parser.add_argument('--count', type=int, choices=[1,6])
    parser.add_argument('--resolution', choices=['800x600','1280x720'])
    args = parser.parse_args()
    records_path = OUT / (args.mode + '_manifest.json')
    records = json.loads(records_path.read_text()) if records_path.exists() else []
    with tempfile.TemporaryDirectory(prefix='feral-d13c-') as folder:
        temp = Path(folder)
        for name in ['assets','scripts','scenes','shaders','tests','.godot']:
            (temp/name).symlink_to(ROOT/name, target_is_directory=True)
        for resolution in ['800x600','1280x720']:
            if args.resolution and args.resolution != resolution: continue
            width,height = map(int,resolution.split('x'))
            config = (ROOT/'project.godot').read_text()
            config = re.sub(r'viewport_width=\d+',f'viewport_width={width}',config)
            config = re.sub(r'viewport_height=\d+',f'viewport_height={height}',config)
            (temp/'project.godot').write_text(config)
            for count in [1,6]:
                if args.count and args.count != count: continue
                name = f'{args.mode}_{count}_feral_{resolution}'
                log = OUT / (name+'.log')
                telemetry = OUT / (name+'.json')
                assert not log.exists(), 'Preserve earlier attempts; choose a new output for deliberate diagnosis'
                command = [GODOT,'--path',str(temp),'--scene',SCENE,'--resolution',resolution,'--log-file',str(temp/'engine.log')]
                seconds = (9 if count == 1 else 14) if args.mode == 'capture' else 8
                movie = temp/(name+'.avi')
                if args.mode == 'capture':
                    command += ['--fixed-fps','60','--write-movie',str(movie)]
                else:
                    command += ['--disable-vsync','--max-fps','60']
                command += ['--',f'--count={count}','--review-input',f'--seconds={seconds}',f'--result-out={telemetry}']
                if args.mode == 'benchmark': command.append('--benchmark')
                record = {'mode':args.mode,'count':count,'resolution':resolution,'start_utc':datetime.now(timezone.utc).isoformat(),
                          'command':command,'code_sha256':{str(p.relative_to(ROOT)):sha(p) for p in sorted((ROOT/'scripts/dev').glob('feral_combat*.gd'))}}
                print('START',name,flush=True)
                with log.open('w') as stream:
                    result = subprocess.run(command,stdout=stream,stderr=subprocess.STDOUT,timeout=360)
                record.update(exit_code=result.returncode, end_utc=datetime.now(timezone.utc).isoformat(), log_sha256=sha(log))
                record['engine_errors'] = bool(re.search(r'ERROR|WARNING',log.read_text()))
                if args.mode == 'capture' and result.returncode == 0:
                    target=OUT/(name+'_clean.mp4')
                    assert not target.exists()
                    subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-i',str(movie),'-an','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',str(target)],check=True)
                    probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height,nb_frames,r_frame_rate,duration','-of','json',str(target)]))['streams'][0]
                    assert (probe['width'],probe['height'])==(width,height),probe
                    record.update(file=target.name, sha256=sha(target), video=probe)
                    movie.unlink()
                if telemetry.exists(): record['telemetry_sha256']=sha(telemetry)
                records.append(record)
                records_path.write_text(json.dumps(records,indent=2)+'\n')
                print('END',name,'exit',result.returncode,'errors',record['engine_errors'],flush=True)
                if result.returncode or record['engine_errors']: raise RuntimeError('See preserved log: '+str(log))
    print(args.mode.upper()+'_FINISHED',flush=True)

if __name__ == '__main__': main()
