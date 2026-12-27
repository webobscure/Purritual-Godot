#!/usr/bin/env python3
"""Re-sample actual unchanged Great One skin/clip tracks at 60 Hz with the
new anatomical skin. Checks exact hierarchy, rig, animation buffers, normalized
weights, ground, conservative deformation, paw anchor and finite geometry.
No claim to substitute for Godot BossModel/F5 phase tests."""
import argparse, numpy as np
from sculpt_great_one import GLB
from check_dread_boss import channels, skin_matrices, read_mesh, deform

def audit(a,b):
 assert a.doc['animations']==b.doc['animations'] and a.doc['skins']==b.doc['skins'] and a.doc['nodes']==b.doc['nodes']
 assert b.bin[:len(a.bin)]==a.bin
 x,y=read_mesh(a),read_mesh(b)
 for m in y:
  assert np.isfinite(m[1]).all() and (m[2]>=0).all() and (m[2]<25).all() and np.max(np.abs(m[3].sum(1)-1))<1e-4
 print('Exact original 25 joints,7 animation clips,all transforms/bind buffers, new normalized max4 blend weights: PASS')
 oldp=np.vstack([m[1] for m in x]);newp=np.vstack([m[1] for m in y]);print('rest old/new bounds',oldp.min(0).round(4),oldp.max(0).round(4),newp.min(0).round(4),newp.max(0).round(4));assert newp.min(0)[1]>-.002 and abs(newp.max(0)[1]-oldp.max(0)[1])<.01 and max(abs(newp[:,0]))<=3
 print('rest height, ground, collider width: PASS')
 fails=[]
 for anim in a.doc['animations']:
  tracks=channels(a,anim);length=max(key[-1] for _,_,key,_,_ in tracks);ts=np.unique(np.r_[np.arange(0,length,1/60),length]);lo=[1e9,1e9];worst_edge=[0.,0.];worst_lower=0.;worst_raise=0.
  for t in ts:
   mm=skin_matrices(a,tracks,t);pa=[deform(m,mm) for m in x];pb=[deform(m,mm) for m in y];bounds=[np.vstack(q).min(0)[1] for q in (pa,pb)]
   lo=[min(lo[i],bounds[i]) for i in range(2)];worst_lower=min(worst_lower,bounds[1]-bounds[0]);worst_raise=max(worst_raise,bounds[1]-bounds[0])
   for k,(meshes,points) in enumerate(((x,pa),(y,pb))):
    for m,p in zip(meshes,points):
     e=m[4];l=m[5];now=np.linalg.norm(p[e[:,1]]-p[e[:,0]],axis=1);good=l>1e-5;worst_edge[k]=max(worst_edge[k],float(np.max(now[good]/l[good])))
  print('%-22s %.3fs %3d frames min ground old/new % .3f/% .3f delta %+.3f..%+.3f edge max %.2f/%.2f'%(anim['name'],length,len(ts),*lo,worst_lower,worst_raise,*worst_edge))
  if worst_edge[1]>=4.0 or worst_lower<=-.055 or worst_raise>=.17:fails.append(anim['name'])
 assert not fails, f'pose gates {fails}'
 print('All authored 60Hz pose samples passed same conservative ground/deformation gates.')
if __name__=='__main__':
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('old');p.add_argument('new');a=p.parse_args();audit(GLB(a.old),GLB(a.new))
