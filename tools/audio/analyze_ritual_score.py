#!/usr/bin/env python3
"""Measure decoded audio (including the actual last→first PCM step), not the WAV master."""
from pathlib import Path
import hashlib, json, re, subprocess
import numpy as np
root=Path(__file__).resolve().parents[2]
for name,seconds,loops in [('threshold',64,True),('ashen_crown',48,True),('first_breath',26,False)]:
    path=root/'assets/audio/score'/f'{name}.ogg'
    data=subprocess.check_output(['ffmpeg','-v','error','-i',str(path),'-f','f32le','pipe:1'])
    x=np.frombuffer(data,'<f4').reshape(-1,2)
    assert len(x)==32000*seconds
    delta=np.abs(x[-1]-x[0]); step99=np.percentile(np.abs(np.diff(x,axis=0)),99,axis=0)
    # A seamless join must be within ordinary signal slope in both channels.
    if loops: assert np.all(delta<step99)
    else: assert abs(x[-1]).max()<.0001
    levels=subprocess.run(['ffmpeg','-hide_banner','-nostats','-i',str(path),'-af','ebur128=peak=true','-f','null','-'],capture_output=True,check=True)
    summary=levels.stderr.decode().split('Summary:')[-1]
    lufs=float(re.search(r'I:\s+(-?[\d.]+) LUFS',summary)[1])
    tp=float(re.search(r'Peak:\s+(-?[\d.]+) dBFS',summary)[1])
    assert -34<lufs<-18 and tp<-8
    print(json.dumps(dict(asset=path.name,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),frames=len(x),duration=seconds,loop=loops,pcm_sha256=hashlib.sha256(data).hexdigest(),sr=32000,channels=2,lufs=lufs,dbtp=tp,range_lu=float(re.search(r'LRA:\s+([\d.]+) LU',summary)[1]),seam_step=delta.tolist(),natural_step_p99=step99.tolist())))
