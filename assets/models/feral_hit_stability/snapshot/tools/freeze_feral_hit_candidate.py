#!/usr/bin/env python3
"""Copy the selected development candidates without altering any animation assets."""
import hashlib
import json
from pathlib import Path
import shutil
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / 'assets/models/feral_hit_stability'

def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()

def main():
    if DEST.exists():
        raise SystemExit('Snapshot already exists; refusing to overwrite it')
    assert sha(ROOT / 'scripts/dev/feral_hit_impulse_view.gd') == '04b19972b49b639153fbda3fadcb3d861bab1bb94afac16c2e6cae075afdb651'
    DEST.mkdir()
    (DEST / '.gdignore').write_text('')
    files = set()
    for folder, pattern in [('scripts/dev', 'feral*'), ('scenes/dev', 'feral*'), ('tests', 'feral*'), ('tools', '*feral*')]:
        files.update(p for p in (ROOT / folder).glob(pattern) if p.is_file())
    for name in ['feral_animation', 'feral_readability', 'feral_hit']:
        for sub in ['source', 'export']:
            files.update(p for p in (ROOT / 'assets/models' / name / sub).rglob('*')
                         if p.is_file() and p.name != '.DS_Store')
    review = ROOT / 'assets/models/feral_hit_impulse/review'
    files.update(p for p in review.iterdir() if p.is_file())
    files.add(ROOT / 'assets/models/feral_final_review/review/phase_018_arena_clear_800x600_unlabeled.mp4')
    files.add(ROOT / 'assets/models/feral_run_recovery/review/single_run_fixed_side_800x600_clean.mp4')
    files.update((ROOT / 'docs/reports').glob('*FERAL*'))
    files.update((ROOT / 'docs/reports').glob('*HIT*'))
    files.update(ROOT / name for name in ['project.godot', 'run_all_tests.sh', 'run_tests.sh', 'tests/enemy_load_test.gd', 'tests/enemy_load_test.tscn'])
    entries = []
    for src in sorted(files):
        rel = src.relative_to(ROOT).as_posix()
        dst = DEST / 'snapshot' / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        digest = sha(src)
        assert sha(dst) == digest
        entries.append({'path': rel, 'bytes': src.stat().st_size, 'sha256': digest})
    content_id = hashlib.sha256(json.dumps(entries, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
    manifest = {
        'created_utc': datetime.now(timezone.utc).isoformat(),
        'snapshot_id': 'D13-B2-AB-' + content_id[:16], 'content_sha256': content_id,
        'candidate_A': {'id': 'A-107ea9f7d235', 'entry': 'scripts/dev/feral_run_recovery_view.gd'},
        'candidate_B': {'id': 'B-04b19972b49b', 'entry': 'scripts/dev/feral_hit_impulse_view.gd',
                        'status': 'preferred development candidate; continuous 1x recognition awaits human review'},
        'storage': 'snapshot/<original repository path>; B inherits preserved A code and shared sources',
        'parameters_B': {'primary_peak_s': .08, 'primary_end_s': .19, 'settle_peak_s': .28,
                         'settle_end_s': .44, 'settle_multiplier': -.16, 'scapula_rad': [.20, -.20],
                         'neck_yaw_rad': -.42, 'neck_pitch_rad': -.18, 'head_counter_yaw_rad': .12,
                         'hit_duration_s': .6, 'source_of_truth': 'scripts/dev/feral_hit_impulse_view.gd and inherited frozen scripts'},
        'files': entries,
    }
    (DEST / 'freeze_manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    baseline = []
    for p in sorted(ROOT.rglob('*')):
        rel = p.relative_to(ROOT)
        if any(x in {'.git', '.godot', '.omc', '__pycache__', '.agents', '.codex', '.aws'} for x in rel.parts):
            continue
        if DEST in p.parents or not p.is_file() or p.name == '.DS_Store':
            continue
        baseline.append({'path': rel.as_posix(), 'sha256': sha(p)})
    (DEST / 'preservation_baseline.json').write_text(json.dumps(baseline, indent=2) + '\n')
    print(json.dumps({'snapshot_id': manifest['snapshot_id'], 'snapshot_files': len(entries),
                      'protected_files': len(baseline), 'content_sha256': content_id}, indent=2))

if __name__ == '__main__':
    main()
