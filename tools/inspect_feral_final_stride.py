"""Dense first-stride evidence; still a frame-based check, not 1x perception."""
from pathlib import Path
import json
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_final_review/review'
rows = json.loads((OUT / 'review_clips.json').read_text())['clips']
rows = [r for r in rows if r['resolution'] == '800x600' and r['view'] in ('side', 'threequarter')]
for row in rows:
    target = OUT / 'evidence' / (Path(row['file']).stem + '_first_stride_dense.jpg')
    subprocess.run([
        'ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-threads', '2',
        '-i', str(OUT / row['file']), '-vf',
        'trim=start=2.55:end=3.15,setpts=PTS-STARTPTS,fps=20,scale=400:300,tile=4x3',
        '-frames:v', '1', str(target)
    ], check=True)
    print(target.name, flush=True)
(OUT / 'evidence/first_stride_sampling.json').write_text(json.dumps({
    'method': 'Frame-by-frame only. No normal-speed perceptual claim.',
    'times_s': [round(2.55 + i * .05, 2) for i in range(12)],
    'views': ['side', 'threequarter'],
    'phases': [.02, .18, .36, .54, .72, .90],
    'source_resolution': '800x600',
    'sheets': len(rows)
}, indent=2))
