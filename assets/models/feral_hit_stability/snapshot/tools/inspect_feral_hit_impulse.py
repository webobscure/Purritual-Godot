"""Frame-only QA evidence. Full-frame samples are reduced, never enlarged."""
from pathlib import Path
import json
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_hit_impulse/review'
manifest = json.loads((OUT / 'review_manifest.json').read_text())
evidence = OUT / 'evidence'
evidence.mkdir(exist_ok=True)
for row in manifest['clips']:
    name = Path(row['file']).stem
    for suffix, filters in [
        ('hit', 'trim=start=1.95:end=2.55,setpts=PTS-STARTPTS,fps=20,scale=400:300,tile=4x3'),
        ('cycles', 'trim=start=2.5:end=6.5,setpts=PTS-STARTPTS,fps=5,scale=400:300,tile=5x4'),
    ]:
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-i', str(OUT / row['file']), '-vf', filters, '-frames:v', '1', str(evidence / (name + '_' + suffix + '.jpg'))], check=True)
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-ss', '2.066667', '-i', str(OUT / row['file']), '-frames:v', '1', str(evidence / (name + '_peak_native.png'))], check=True)
    print(name, flush=True)
(evidence / 'sampling.json').write_text(json.dumps({
    'method': 'Frame-by-frame only, not continuous 1x perception or approval.',
    'hit_times_s': [round(1.95 + i * .05, 2) for i in range(12)],
    'cycle_times_s': [round(2.5 + i * .2, 2) for i in range(20)],
    'sheet_frame_size': '400x300, reduced full 800x600 image, no crop or enlargement',
    'native_peak_frame_s': 2.066667,
    'clips': 7,
}, indent=2))
