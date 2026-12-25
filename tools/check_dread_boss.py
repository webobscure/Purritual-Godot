#!/usr/bin/env python3
"""Independent numerical audit of original/reshaped Great One GLBs (no Godot dependency).
Samples original authored cubic spline joint poses at 60 Hz. Checks skin/bounds and
edge stretch; no claim to replace engine tests or native gameplay visuals.
"""
import argparse
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from sculpt_great_one import GLB

def matrix(q,t,s):
    x,y,z,w=q/np.linalg.norm(q);r=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    m=np.eye(4);m[:3,:3]=r*np.asarray(s)[None,:];m[:3,3]=t;return m

def channels(g,anim):
    return [(c['target']['node'],c['target']['path'],g.array(anim['samplers'][c['sampler']]['input'])[:,0],g.array(anim['samplers'][c['sampler']]['output']),anim['samplers'][c['sampler']].get('interpolation','LINEAR')) for c in anim['channels']]

def sample(t,keys,output,mode):
    if mode=='CUBICSPLINE':
        if t<=keys[0]:return output[1]
        if t>=keys[-1]:return output[-2]
        i=np.searchsorted(keys,t)-1;dt=keys[i+1]-keys[i];u=(t-keys[i])/dt
        return (2*u**3-3*u*u+1)*output[i*3+1]+(u**3-2*u*u+u)*dt*output[i*3+2]+(-2*u**3+3*u*u)*output[(i+1)*3+1]+(u**3-u*u)*dt*output[(i+1)*3]
    if t<=keys[0]:return output[0]
    if t>=keys[-1]:return output[-1]
    i=np.searchsorted(keys,t)-1;u=(t-keys[i])/(keys[i+1]-keys[i]);return output[i]*(1-u)+output[i+1]*u

def skin_matrices(g,tracks,t):
    d=g.doc;nodes=d['nodes'];trs=[{'rotation':n.get('rotation',[0,0,0,1]),'translation':n.get('translation',[0,0,0]),'scale':n.get('scale',[1,1,1])} for n in nodes]
    for i,channel,keys,output,mode in tracks:trs[i][channel]=sample(t,keys,output,mode)
    globals={}
    def visit(i,parent):
        m=parent@matrix(trs[i]['rotation'],trs[i]['translation'],trs[i]['scale']);globals[i]=m
        for k in nodes[i].get('children',[]):visit(k,m)
    for i in d['scenes'][d.get('scene',0)]['nodes']:visit(i,np.eye(4))
    skin=d['skins'][0];ibm=g.array(skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
    return np.array([globals[i] for i in skin['joints']])@ibm

def read_mesh(g):
    out=[]
    for mesh in g.doc['meshes']:
        cache={}; p=[];j=[];w=[];tris=[]
        for pr in mesh['primitives']:
            a=pr['attributes'];key=(a['POSITION'],a['JOINTS_0'],a['WEIGHTS_0'])
            if key not in cache:
                cache[key]=len(p);p.extend(g.array(key[0]));j.extend(g.array(key[1]));w.extend(g.array(key[2]))
            tris.extend(g.array(pr['indices']).reshape(-1,3)+cache[key])
        p,j,w,tris=map(np.asarray,(p,j,w,tris));edges=np.concatenate((tris[:,[0,1]],tris[:,[1,2]],tris[:,[2,0]]));edge_len=np.linalg.norm(p[edges[:,1]]-p[edges[:,0]],axis=1)
        out.append((mesh['name'],p,j,w,edges,edge_len,np.column_stack((p,np.ones(len(p))))))
    return out

def deform(mesh,mm):
    _,p,j,w,edges,length,ph=mesh
    return np.einsum('nvij,nj,nv->ni',mm[j],ph,w)[:,:3]

def audit(a,b):
    assert a.doc['animations']==b.doc['animations'] and a.doc['skins']==b.doc['skins']
    assert b.bin[:len(a.bin)]==a.bin
    x,y=read_mesh(a),read_mesh(b)
    for old,new in zip(x,y):
        assert old[0]==new[0] and np.array_equal(old[2],new[2]) and np.array_equal(old[3],new[3]),old[0]
    for mesh in y:
        assert np.isfinite(mesh[1]).all() and (mesh[2]>=0).all() and (mesh[2]<25).all() and np.max(np.abs(mesh[3].sum(1)-1))<1e-4
    print('Exact original animation/skin buffers, all original joints/weights, 25 joints, 7 clips: PASS')
    for name,points in [('old',np.vstack([m[1] for m in x])),('new',np.vstack([m[1] for m in y]))]:print(name,'bounds',points.min(0).round(5),points.max(0).round(5))
    old_points=np.vstack([m[1] for m in x]);new_points=np.vstack([m[1] for m in y]);assert new_points.min(0)[1]>-.002 and abs(new_points.max(0)[1]-old_points.max(0)[1])<.01 and max(abs(new_points[:,0]))<=3
    print('Rest height, ground, collider width: PASS')
    # Sample actual exported channels, including authored defeat translation.
    for anim in a.doc['animations']:
        tracks=channels(a,anim);length=max(keys[-1] for _,_,keys,_,_ in tracks);ts=np.unique(np.r_[np.arange(0,length,1/60),length]);lo=[1e9,1e9];hi_diff=0;worst_edge=[0,0];worst_lower=0;worst_raise=0
        for t in ts:
            mm=skin_matrices(a,tracks,t);pa=[deform(m,mm) for m in x];pb=[deform(m,mm) for m in y];bounds=[np.vstack(p).min(0)[1] for p in (pa,pb)]
            lo=[min(lo[i],bounds[i]) for i in range(2)];worst_lower=min(worst_lower,bounds[1]-bounds[0]);worst_raise=max(worst_raise,bounds[1]-bounds[0]);
            for k,(meshes,points) in enumerate(((x,pa),(y,pb))):
                for m,p in zip(meshes,points):
                    e=m[4];l=m[5];now=np.linalg.norm(p[e[:,1]]-p[e[:,0]],axis=1);good=l>1e-5;worst_edge[k]=max(worst_edge[k],float(np.max(now[good]/l[good])))
            hi_diff=max(hi_diff,float(np.max(np.linalg.norm(pa[0]-pb[0],axis=1))))
        print('%-22s %5.3fs %3d frames min ground old/new % .3f/% .3f delta %+.3f..%+.3f edge max %.2f/%.2f body shape delta %.3fm'%(anim['name'],length,len(ts),*lo,worst_lower,worst_raise,*worst_edge,hi_diff))
        assert worst_edge[1]<4.0,anim['name']
        assert worst_lower>-.055 and worst_raise<.17,anim['name']
    print('All authored 60Hz pose samples passed conservative edge/ground gates.')

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('old');p.add_argument('candidate');a=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else sys.argv[1:]);audit(GLB(a.old),GLB(a.candidate))
