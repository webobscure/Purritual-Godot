"""Native 1x review: exact .18 A/B, six-phase reel, one studio shot."""
from pathlib import Path
import hashlib
import json
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_hit_impulse/review'
OLD = ROOT / 'assets/models/feral_final_review/review'
records = json.loads((OUT / 'capture_manifest.json').read_text())
assert len(records) == 7
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
def run(*args):
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', *args, '-an', '-c:v', 'libx264', '-crf', '16', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', str(target)], check=True)
clips = []
for row in records:
    assert abs(row['phase'] - row['actual_phase']) < 1e-6
    source = OUT / row['file']
    assert sha(source) == row['sha256']
    target = OUT / row['file'].replace('_source.mp4', '_clean.mp4')
    if row['view'] == 'threequarter':
        target = OUT / 'hit_impulse_candidate_studio_018_800x600.mp4'
    run('-i', str(source), '-vf', 'trim=end_frame=390,setpts=PTS-STARTPTS,drawbox=x=8:y=8:w=360:h=48:color=black:t=fill')
    clips.append({**row, 'source': row['file'], 'source_sha256': row['sha256'], 'file': target.name, 'sha256': sha(target), 'frames': 390, 'duration_s': 6.5})
def concat(inputs, filename):
    global target
    target = OUT / filename
    args = []
    filters = []
    for i, path in enumerate(inputs):
        args += ['-i', str(path)]
        filters.append(f'[{i}:v]trim=start_frame=90:end_frame=366,setpts=PTS-STARTPTS[v{i}]')
    filters.append(''.join(f'[v{i}]' for i in range(len(inputs))) + f'concat=n={len(inputs)}:v=1:a=0[out]')
    run(*args, '-filter_complex', ';'.join(filters), '-map', '[out]')
    return {'file': filename, 'sha256': sha(target), 'fps': 60, 'resolution': '800x600', 'duration_s': 4.6 * len(inputs), 'episode_s': 4.6, 'source_frames': [90, 366], 'labels': False, 'event_cues': False, 'speed': 1}
old_clips = json.loads((OLD / 'clear_review_clips.json').read_text())['clips']
control = next(r for r in old_clips if r['phase'] == .18 and r['resolution'] == '800x600')
control_path = OLD / control['file']
assert control['actual_entry_phase'] == .18 and sha(control_path) == control['sha256']
new_018 = next(r for r in clips if r['phase'] == .18 and r['view'] == 'arena')
ab = concat([control_path, OUT / new_018['file']], 'hit_impulse_candidate_ab_018_800x600.mp4')
ab['order'] = ['preserved current candidate', 'one upper-body impulse variant']
ab['phase'] = .18
ab['control_source'] = str(control_path.relative_to(ROOT))
ab['control_sha256'] = sha(control_path)
ab['new_source'] = new_018['file']
phases = [.02, .18, .36, .54, .72, .90]
reel = concat([OUT / next(r['file'] for r in clips if r['phase'] == p and r['view'] == 'arena') for p in phases], 'hit_impulse_candidate_six_phases_800x600.mp4')
reel['phases'] = phases
studio = next(r for r in clips if r['view'] == 'threequarter')
(OUT / 'review_manifest.json').write_text(json.dumps({'clips': clips, 'ab': ab, 'reel': reel, 'studio': studio['file'], 'presentation': 'Native 800x600, 60 fps, normal speed. Only the old technical caption rectangle is hidden. No crop, upscaling, state/event label, retiming, brightness/color change or added effects.'}, indent=2))
print('IMPULSE_ASSEMBLED: seven new shots, current control reused, three review deliverables')
