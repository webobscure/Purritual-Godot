"""Only seven new native shots. Reuse the frozen .18 control for the A/B."""
from pathlib import Path
import argparse
import hashlib
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_hit_impulse/review'
GODOT = '/Applications/Godot.app/Contents/MacOS/Godot'
parser = argparse.ArgumentParser()
parser.add_argument('--stage', choices=['control', 'phases'], required=True)
args = parser.parse_args()
jobs = [(.18, 'arena'), (.18, 'threequarter')] if args.stage == 'control' else [(p, 'arena') for p in [.02, .36, .54, .72, .90]]
baseline = json.loads((OUT / 'preservation_baseline.json').read_text())
manifest_path = OUT / 'capture_manifest.json'
records = json.loads(manifest_path.read_text()) if manifest_path.exists() else []
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
with tempfile.TemporaryDirectory(prefix='feral-upper-hit-') as folder:
    temp = Path(folder)
    for name in ['assets', 'scripts', 'scenes', 'shaders', 'tests', '.godot']:
        (temp / name).symlink_to(ROOT / name, target_is_directory=True)
    config = (ROOT / 'project.godot').read_text()
    config = re.sub(r'viewport_width=\d+', 'viewport_width=800', config)
    config = re.sub(r'viewport_height=\d+', 'viewport_height=600', config)
    (temp / 'project.godot').write_text(config)
    for phase, view in jobs:
        for source in ['scripts/dev/feral_run_recovery_view.gd', 'scripts/dev/feral_final_review_preview.gd', 'scripts/dev/feral_run_recovery_preview.gd']:
            assert sha(ROOT / source) == baseline[source]
        name = f'impulse_phase_{round(phase*100):03d}_{view}_800x600'
        target = OUT / (name + '_source.mp4')
        assert not target.exists(), 'Never overwrite an existing take'
        movie = temp / (name + '.avi')
        log = OUT / (name + '.log')
        command = [GODOT, '--path', str(temp), '--scene', 'res://scenes/dev/feral_hit_impulse_preview.tscn', '--resolution', '800x600', '--fixed-fps', '60', '--write-movie', str(movie), '--log-file', str(temp / 'engine.log'), '--', '--revision=fixed', f'--view={view}', '--gait=run', '--sequence=single', f'--phase={phase}']
        print(name, flush=True)
        with log.open('w') as stream:
            subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT, check=True, timeout=240)
        text = log.read_text()
        assert not re.search('ERROR|WARNING', text), text
        event = re.search(r'RECOVERY_EVENT t=(\S+) actual_entry_phase=(\S+)', text)
        assert event and abs(float(event[2]) - phase) < 1e-6
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-i', str(movie), '-an', '-c:v', 'libx264', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', str(target)], check=True)
        movie.unlink()
        records.append({'phase': phase, 'actual_phase': float(event[2]), 'event_process_time': float(event[1]), 'view': view, 'resolution': '800x600', 'fps': 60, 'file': target.name, 'sha256': sha(target), 'command': command, 'impulse_script_sha256': sha(ROOT / 'scripts/dev/feral_hit_impulse_view.gd'), 'preview_script_sha256': sha(ROOT / 'scripts/dev/feral_hit_impulse_preview.gd')})
        manifest_path.write_text(json.dumps(records, indent=2))
print('IMPULSE_CAPTURE_DONE', len(records))
