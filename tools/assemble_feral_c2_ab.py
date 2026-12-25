#!/usr/bin/env python3
"""D13-C2 A/B clips: CONTROL (left) and C2 (right), the same simulation ticks of the same
Feral from the close-up camera, 60 fps = normal speed. No labels drawn on the frames."""
from pathlib import Path
import shutil
import subprocess
import tempfile

B = Path(__file__).resolve().parents[1] / 'assets/models/feral_combat/c2'
CLIPS = [('ab_idle_support_relocation', 'serial0', 0.30, 0.90), ('ab_turn_support', 'serial0', 4.90, 5.50),
         ('ab_hit_step_handover', 'serial0', 6.80, 7.30), ('ab_knockback_facing', 'serial9', 13.10, 13.70),
         ('ab_death_from_hit', 'serial45', 56.60, 57.20)]
for name, src, t0, t1 in CLIPS:
    out = B / f'{name}.mp4'
    if out.exists():
        continue
    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        for side in ['control', 'c2']:
            (tmp / side).mkdir()
            frames = sorted(p for p in (B / f'ab_{side}_{src}').glob('t*.png') if t0 - 1e-6 <= float(p.stem[1:]) <= t1 + 1e-6)
            for i, p in enumerate(frames):
                shutil.copy(p, tmp / side / f'{i:04d}.png')
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-framerate', '60', '-i', str(tmp / 'control/%04d.png'),
                        '-framerate', '60', '-i', str(tmp / 'c2/%04d.png'), '-filter_complex',
                        '[0:v]pad=iw+8:ih:0:0:color=0xd9a85c[a];[a][1:v]hstack', '-c:v', 'libx264', '-crf', '16',
                        '-pix_fmt', 'yuv420p', '-movflags', '+faststart', str(out)], check=True)
        print('A/B', out.name, len(list((tmp / 'control').iterdir())), 'frames')
