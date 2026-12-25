#!/usr/bin/env python3
"""D13-C2 runs, one at a time (never in parallel), from a temporary project whose files
are links to this repository — except, for the CONTROL variant, the three D13-C dev scripts,
which are the frozen candidate copies (assets/models/feral_combat/candidate_sources/).

  review_feral_c2.py closeup  <variant> <serial> <t0> <t1> <name>   PNGs of one Feral (60 fps)
  review_feral_c2.py session  <variant> <count> <seconds> <name> [--measure]   windowed telemetry
  review_feral_c2.py movie    <variant> <count> <seconds> <name>    native 800x600 MP4, 60 fps
variant: control | c2
Outputs go to assets/models/feral_combat/c2/<name>*; existing outputs are never replaced.
"""
from pathlib import Path
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_combat/c2'
GODOT = '/Applications/Godot.app/Contents/MacOS/Godot'
SCENE = 'res://tests/feral_c2_session.tscn'
DEV = ['feral_combat_adapter.gd', 'feral_combat_pose.gd', 'feral_combat_preview.gd']


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def project(temp, variant, size):
    for name in ['assets', 'scenes', 'shaders', 'tests', '.godot']:
        (temp / name).symlink_to(ROOT / name, target_is_directory=True)
    scripts = temp / 'scripts'
    scripts.mkdir()
    for sub in (ROOT / 'scripts').iterdir():
        if sub.name != 'dev':
            (scripts / sub.name).symlink_to(sub, target_is_directory=sub.is_dir())
    dev = scripts / 'dev'
    dev.mkdir()
    frozen = ROOT / 'assets/models/feral_combat/candidate_sources/scripts/dev'
    for f in (ROOT / 'scripts/dev').iterdir():
        source = frozen / f.name if variant == 'control' and f.name in DEV else f
        (dev / f.name).symlink_to(source)
    w, h = size
    config = (ROOT / 'project.godot').read_text()
    config = re.sub(r'viewport_width=\d+', f'viewport_width={w}', config)
    config = re.sub(r'viewport_height=\d+', f'viewport_height={h}', config)
    (temp / 'project.godot').write_text(config)
    return {f: sha(dev / f) for f in DEV}


def main():
    mode, variant = sys.argv[1], sys.argv[2]
    assert variant in ('control', 'c2')
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='feral-c2-') as folder:
        temp = Path(folder)
        code = project(temp, variant, (800, 600))
        base = [GODOT, '--path', str(temp), '--scene', SCENE, '--resolution', '800x600', '--log-file', str(temp / 'engine.log')]
        if mode == 'closeup':
            serial, t0, t1, name = sys.argv[3:7]
            target = OUT / name
            assert not target.exists(), target
            cmd = base + ['--fixed-fps', '60', '--', '--count=6', f'--session-seconds={float(t1) + .05}',
                          f'--out={target}.json', f'--closeup={serial}:{t0}:{t1}', f'--closeup-out={target}', '--respawn-immediate']
        elif mode == 'session':
            count, seconds, name = sys.argv[3:6]
            target = OUT / name
            assert not Path(f'{target}.json').exists(), target
            cmd = base + ['--disable-vsync', '--max-fps', '60', '--', f'--count={count}', f'--session-seconds={seconds}', f'--out={target}.json']
            if '--measure' in sys.argv:
                cmd.append('--measure')
        else:
            count, seconds, name = sys.argv[3:6]
            target = OUT / name
            assert not Path(f'{target}.mp4').exists(), target
            movie = temp / 'take.avi'
            cmd = base + ['--fixed-fps', '60', '--write-movie', str(movie), '--', f'--count={count}',
                          f'--session-seconds={seconds}', f'--out={target}.json']
        log = Path(f'{target}.log')
        record = {'mode': mode, 'variant': variant, 'argv': sys.argv[1:], 'start_utc': datetime.now(timezone.utc).isoformat(),
                  'command': cmd, 'dev_code_sha256': code}
        with log.open('w') as stream:
            result = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT, timeout=900)
        text = log.read_text()
        record.update(exit_code=result.returncode, end_utc=datetime.now(timezone.utc).isoformat(),
                      engine_errors=len(re.findall(r'SCRIPT ERROR|^ERROR|WARNING', text, re.M)))
        if mode == 'movie' and result.returncode == 0:
            mp4 = Path(f'{target}.mp4')
            subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-i', str(movie), '-an', '-c:v', 'libx264',
                            '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', str(mp4)], check=True)
            probe = json.loads(subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries',
                                                        'stream=width,height,nb_frames,r_frame_rate,duration', '-of', 'json', str(mp4)]))
            record.update(file=mp4.name, sha256=sha(mp4), video=probe['streams'][0])
        manifest = OUT / 'runs_manifest.json'
        runs = json.loads(manifest.read_text()) if manifest.exists() else []
        runs.append(record)
        manifest.write_text(json.dumps(runs, indent=2) + '\n')
        print('RUN', mode, variant, sys.argv[3:], 'exit', result.returncode, 'engine_errors', record['engine_errors'], flush=True)


if __name__ == '__main__':
    main()
