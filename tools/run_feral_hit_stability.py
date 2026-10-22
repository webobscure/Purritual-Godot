#!/usr/bin/env python3
"""One sequential full regression; exactly three diagnostics only on ENEMY LOAD failure.
Does not change test code, thresholds, Godot arguments, or test aggregation.
"""
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import select
import subprocess
import time
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models/feral_hit_stability/runs'
GODOT = '/Applications/Godot.app/Contents/MacOS/Godot'
PATTERN = re.compile(r'Godot.app/Contents/MacOS/Godot|(?:^|/)ffmpeg(?: |$)|capture_feral|(?:^|/)run_(?:all_)?tests.sh')

def utc():
    return datetime.now(timezone.utc).isoformat()

def inventory():
    p = subprocess.run(['ps', '-axo', 'pid=,ppid=,etime=,%cpu=,args='], capture_output=True, text=True)
    return {'utc': utc(), 'ps_exit': p.returncode, 'error': p.stderr.strip(),
            'relevant_processes': [line.strip() for line in p.stdout.splitlines() if PATTERN.search(line)]}

def run(name, only=None):
    env = dict(os.environ)
    env['GODOT'] = GODOT
    env.pop('ONLY', None)
    env.pop('TEST_FRAMES', None)
    if only is not None:
        env['ONLY'] = only
    meta = {'name': name, 'start_utc': utc(), 'command': ['./run_all_tests.sh'],
            'ONLY': only, 'GODOT': GODOT, 'TEST_FRAMES': 'default 400000', 'events': [], 'process_samples': [inventory()]}
    start = time.monotonic()
    path = OUT / (name + '.log')
    if path.exists():
        raise RuntimeError('Refusing to overwrite a previous result: ' + str(path))
    print('START ' + name, flush=True)
    proc = subprocess.Popen(['./run_all_tests.sh'], cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    remaining = b''
    last_sample = time.monotonic()
    with path.open('wb') as log:
        while True:
            ready, _, _ = select.select([proc.stdout], [], [], 15)
            if ready:
                chunk = os.read(proc.stdout.fileno(), 65536)
                if not chunk:
                    break
                log.write(chunk)
                log.flush()
                remaining += chunk
                lines = remaining.split(b'\n')
                remaining = lines.pop()
                for raw in lines:
                    line = raw.decode(errors='replace')
                    if line.startswith('=== ') or line.startswith('REGRESSION:') or 'SUITE FAILED' in line or line.startswith('  LOAD'):
                        print(line, flush=True)
                        meta['events'].append({'utc': utc(), 'line': line})
                        if line.startswith('=== '):
                            meta['process_samples'].append(inventory())
            if time.monotonic() - last_sample >= 20:
                meta['process_samples'].append(inventory())
                last_sample = time.monotonic()
    meta.update(exit_code=proc.wait(), end_utc=utc(), elapsed_s=round(time.monotonic() - start, 3))
    content = path.read_bytes()
    meta['log_sha256'] = hashlib.sha256(content).hexdigest()
    text = content.decode(errors='replace')
    meta['summary'] = next((s for s in text.splitlines() if s.startswith('REGRESSION:')), None)
    meta['load_lines'] = [s.strip() for s in text.splitlines() if s.startswith('  LOAD')]
    meta['enemy_load_failed'] = 'failed: ENEMY LOAD (headless)' in text
    meta['process_samples'].append(inventory())
    (OUT / (name + '.json')).write_text(json.dumps(meta, indent=2) + '\n')
    print('END ' + name + ': ' + str(meta['exit_code']), flush=True)
    return meta

def main():
    OUT.mkdir(exist_ok=False)
    preflight = inventory()
    (OUT / 'preflight.json').write_text(json.dumps({'utc': utc(), 'platform': platform.platform(),
        'godot_version': subprocess.check_output([GODOT, '--version'], text=True).strip(),
        'processes': preflight, 'policy': 'one full run; exactly three separate sequential diagnostics only if ENEMY LOAD fails'}, indent=2) + '\n')
    if preflight['ps_exit'] or preflight['relevant_processes']:
        raise RuntimeError('Preflight requires an empty relevant-process inventory; no tests started')
    full = run('full_sequential')
    results = {'full': full, 'diagnostics': []}
    (OUT / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
    if full['enemy_load_failed']:
        for number in range(1, 4):
            results['diagnostics'].append(run('enemy_load_diagnostic_' + str(number), '^enemy_load_test$'))
            (OUT / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
    print('FINISHED: all scheduled results preserved', flush=True)

if __name__ == '__main__':
    main()
