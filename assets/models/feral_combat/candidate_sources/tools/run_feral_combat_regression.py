#!/usr/bin/env python3
"""Exactly one full sequential run. No conditional retry or isolated re-runs."""
import importlib.util
import json
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('stability_runner', root/'tools/run_feral_hit_stability.py')
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
runner.OUT = root/'assets/models/feral_combat/regression'
runner.OUT.mkdir(exist_ok=False)
preflight = runner.inventory()
(runner.OUT/'preflight.json').write_text(json.dumps(preflight,indent=2)+'\n')
if preflight['ps_exit'] or preflight['relevant_processes']:
    raise RuntimeError('Relevant processes already active: no full run started')
version = subprocess.check_output([runner.GODOT,'--version'],text=True).strip()
result = runner.run('full_sequential')
(runner.OUT/'result.json').write_text(json.dumps({'godot':version,'full_runs':1,'retries':0,'result':result},indent=2)+'\n')
print('ONE FULL RUN COMPLETE; no retries scheduled',flush=True)
raise SystemExit(result['exit_code'])
