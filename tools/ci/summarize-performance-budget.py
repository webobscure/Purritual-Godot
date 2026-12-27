#!/usr/bin/env python3
"""090 diagnostic aggregate; a failed/short scenario is never silently omitted."""
import json, pathlib, statistics, sys, re, math, hashlib
root=pathlib.Path(sys.argv[1]); rows=[]; loads=[]
seeds={'forest':42,'swamp':42,'graveyard':42,'ruins':42,'peak120':42,'legacy100':2026,'great_one':2,'veiled_oracle':17,'briar_regent':4,'bengal_huntress':1,'lunar_guardian':0}
order=list(seeds); errors=[]
for rep in (1,2,3):
 path=root/f'profile-{rep}.log'; status=path.with_suffix('.status')
 if not path.exists() or not status.exists():errors.append(f'rep {rep}: missing process/status');continue
 text=path.read_text(); mark=f'RESULT: ALL PASS (performance measurement {rep}; diagnostic budgets reported separately)'
 if status.read_text().strip()!='0' or mark not in text or re.search(r'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]',text):errors.append(f'rep {rep}: process/runtime failure')
 rs=[json.loads(line.split(' ',1)[1]) for line in text.splitlines() if line.startswith('PERF_ROW ')]
 ls=[json.loads(line.split(' ',1)[1]) for line in text.splitlines() if line.startswith('PERF_LOAD ')]
 if [r.get('scenario') for r in rs]!=order or len(ls)!=7:errors.append(f'rep {rep}: missing/out-of-order scenario or load')
 rows.extend(rs);loads.extend(ls)
 for r in rs:
  try:
   assert r['rep']==rep and r['seed']==seeds[r['scenario']]
   assert r['physics_samples']['n']>=298 and r['process_samples']['n']>=30 and r['memory_mb_peak']>0 and r['nodes_peak']>0
   assert r['wall_frames']['n']==r['process_samples']['n']==r['physics_per_process_frame']['n']
   assert r['process_cpu_ms']>=0 and r['process_cpu_ms_per_physics_tick']>=0 and r['process_cpu_ms_per_frame']>=0
   assert abs(r['conservative_cpu_p95_ms']-(r['process_samples']['p95']+r['physics_samples']['p95']))<1e-4
   budget=[]
   if r['conservative_cpu_p95_ms']>16.667:budget.append('cpu_p95_ms')
   if r['memory_mb_peak']>512:budget.append('memory_peak_mb')
   if r['nodes_peak']>(10000 if r['kind']=='crowd' else 5000):budget.append('nodes_peak')
   if r['scenario']=='legacy100' and r['physics_samples']['mean']>8:budget.append('legacy100_physics_mean_ms')
   assert budget==r['budget_exceeded']
   if r['kind']=='district':assert r['metadata']['zone']==r['scenario'] and r['hp']==10 and r['enemies_max']==r['cats_max']==0
   if r['scenario']=='peak120':assert r['enemies_min']==r['enemies_max']==120 and r['cats_max']<=11
   if r['scenario']=='legacy100':assert r['enemies_min']==r['enemies_max']==100
   if r['kind']=='boss':assert r['metadata']['boss_id']==r['scenario'] and r['metadata']['accepted_boss_damage']>0 and r['metadata']['dagger_hits']>0 and r['metadata']['real_cues']
   # Existing Feral wall-time counters are diagnostic, not engine/OS CPU.
   # Stable stress actor populations permit exact same-view deltas.
   pose=r['feral_pose']; expected=80 if r['scenario']=='peak120' else 100 if r['scenario']=='legacy100' else 0
   assert pose['matched_views']==pose['start_views']==pose['end_views']==expected
   assert pose['pose_calls']>=0 and pose['pose_wall_us']>=0
   if expected:assert pose['pose_calls']>=expected*298 and pose['mean_pose_wall_us']>0
   else:assert pose['pose_calls']==pose['pose_wall_us']==0
  except (AssertionError, KeyError) as e:errors.append(f'rep {rep} {r.get("scenario")}: sample/fixture/budget accounting mismatch')
 if ls:
  if ls[0]['mode']!='cold_f5' or ls[0]['seed']!=42 or any(x['mode']!='warm_native_restart' for x in ls[1:]) or [x['seed'] for x in ls[1:]]!=[2026,2,17,4,1,0]:errors.append(f'rep {rep}: load sequence mismatch')
if len(rows)!=33 or len(loads)!=21:errors.append(f'expected 33 warmed rows, 21 load rows; got {len(rows)}, {len(loads)}')
# Do not compare different quality configurations or silently wander to a
# different district/sample geometry. Input quantization allows sub-metre
# physical target differences while keeping the same actual zone and seed.
if rows:
 identity=hashlib.sha256((root/'runtime.sha256').read_bytes()).hexdigest() if (root/'runtime.sha256').is_file() else ''
 if not identity or any(r.get('runtime_manifest')!=identity for r in rows) or any(x.get('runtime_manifest')!=identity for x in loads):errors.append('mixed/unverified exact runtime source manifest')
 graphics=rows[0].get('graphics')
 if not graphics or any(r.get('graphics')!=graphics for r in rows) or any(x.get('graphics')!=graphics for x in loads):errors.append('different quality/default graphics configuration')
 for scenario in order:
  rs=[r for r in rows if r.get('scenario')==scenario]
  if len(rs)!=3:continue
  if scenario in ('forest','swamp','graveyard','ruins','peak120'):
   def point(r):return tuple(float(v) for v in r['metadata']['at'].strip('()').split(','))
   positions=[point(r) for r in rs]
   if max(math.dist(a,b) for a in positions for b in positions)>1.0:errors.append(f'{scenario}: different physical sample point (>1m)')
  if scenario=='peak120' and any(r['metadata']['composition']!=rs[0]['metadata']['composition'] for r in rs):errors.append('different peak crowd composition')
  if rs[0]['kind']=='boss' and any(r['metadata']['boss_scene']!=rs[0]['metadata']['boss_scene'] for r in rs):errors.append(f'{scenario}: different native actor scene')

if errors:
 for e in errors:print('[FAIL]',e)
 print('RESULT: INCOMPLETE (no omitted cases counted)');raise SystemExit(1)
print('PERF BUDGET | scenario | process p95 median [min,max] ms | physics p95 median [min,max] ms | CPU conservative p95 median [min,max] ms | actual process CPU mean/physics tick ms [min,max] | actual process CPU/wall ratio [min,max] | wall frame p95 median [min,max] ms | static MiB peak median [min,max] | nodes peak median [min,max] | exceeded repeats')
def span(values):return f'{statistics.median(values):.3f} [{min(values):.3f},{max(values):.3f}]'
for scenario in order:
 rs=[r for r in rows if r['scenario']==scenario]
 metrics=[span([r['process_samples']['p95'] for r in rs]),span([r['physics_samples']['p95'] for r in rs]),span([r['conservative_cpu_p95_ms'] for r in rs]),span([r['process_cpu_ms_per_physics_tick'] for r in rs]),span([r['process_cpu_wall_ratio'] for r in rs]),span([r['wall_frames']['p95'] for r in rs]),span([r['memory_mb_peak'] for r in rs]),span([r['nodes_peak'] for r in rs])]
 exceed=', '.join(f"{r['rep']}:{'/'.join(r['budget_exceeded'])}" for r in rs if r['budget_exceeded']) or 'none'
 print('PERF BUDGET |',scenario,'|',' | '.join(metrics),'|',exceed)
 if scenario in ('peak120','legacy100'):print('FERAL POSE (existing wall timer, not CPU)',scenario,'calls',span([r['feral_pose']['pose_calls'] for r in rs]),'mean pose wall us',span([r['feral_pose']['mean_pose_wall_us'] for r in rs]),'summed pose wall ms/tick',span([r['feral_pose']['pose_wall_ms_per_tick'] for r in rs]))
 if scenario=='legacy100':print('LEGACY100 mean physics ms (original 8ms target, unchanged):', [round(r['physics_samples']['mean'],3) for r in rs])
 recurrent=sorted({b for r in rs for b in r['budget_exceeded'] if sum(b in x['budget_exceeded'] for x in rs)>=2})
 if recurrent:print('PERF_RECURRENT',scenario,recurrent,'engine physics p95/frame',span([r['physics_per_process_frame']['p95'] for r in rs]),'OS CPU mean/tick',span([r['process_cpu_ms_per_physics_tick'] for r in rs]))
for mode in ['cold_f5','warm_native_restart']:
 print('PERF LOAD',mode,'to HUNT ms',span([x['to_hunt_ms'] for x in loads if x['mode']==mode]))
 print('PERF LOAD',mode,'static MiB',span([x['memory_mb'] for x in loads if x['mode']==mode]))
for r in rows:
 if r['budget_exceeded']:print('PERF_EXCEEDED',r['rep'],r['scenario'],r['budget_exceeded'])
print('RESULT: ALL 33 WARMED MEASUREMENTS AND 21 LOAD RECORDS COMPLETE; DIAGNOSTIC BUDGET EXCEEDS ABOVE')
