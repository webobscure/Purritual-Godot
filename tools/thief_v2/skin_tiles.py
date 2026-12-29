"""Original seamless grey rock-python hide. Tile A controls value, N its creases, R keratin gloss."""
from PIL import Image
import numpy as np,sys
from pathlib import Path
w=384
out=Path(sys.argv[1]);out.mkdir(exist_ok=True,parents=True)
y,x=np.mgrid[0:w,0:w].astype(float)/w
tau=2*np.pi
rng=np.random.default_rng(8141902)
warp_x=.018*np.sin(tau*(3*y+x))+.008*np.sin(tau*(8*y-2*x))
warp_y=.015*np.sin(tau*(2*x-y))+.006*np.sin(tau*(7*x+3*y))
u=(x+warp_x)%1; v=(y+warp_y)%1
W,H=10,18
def cell(ix,iy):
    rr=np.random.default_rng((ix%W)+(iy%H)*W+95)
    return (ix+.5+(iy%2)*.44+rr.uniform(-.25,.25))/W,(iy+.5+rr.uniform(-.25,.25))/H,rr.random()
near=np.zeros_like(u)+10; other=near.copy(); individual=np.zeros_like(u)
ix0=np.floor(u*W).astype(int);iy0=np.floor(v*H).astype(int)
features=np.empty((H,W,3))
for j in range(H):
 for i in range(W):
  fx,fy,col=cell(i,j);features[j,i]=[fx*W-i,fy*H-j,col]
for j in (-1,0,1):
 for i in (-1,0,1):
  ix=ix0+i;iy=iy0+j;J=features[iy%H,ix%W];dx=u*W-(ix+J[:,:,0]);dy=v*H-(iy+J[:,:,1])
  dist=(dx*dx+dy*dy)**.5;swap=dist<near;other=np.where(swap,near,np.minimum(other,dist));individual=np.where(swap,J[:,:,2],individual);near=np.minimum(near,dist)
border=np.clip((other-near)*5,0,1)
height=.62*border+.29*np.exp(-1.8*near**2)
# fine dimples and barklike fissures. All frequencies wrap at tile edges.
fold=np.sin(tau*(3*u+1*v)+2.2*np.sin(tau*(v*4+u)));crease=np.exp(-np.abs(fold)*18)
pores=(np.sin(tau*(u*38+v*18))*np.sin(tau*(v*69-u*14)))**8
noise=rng.normal(0,.022,(w,w));height+=.12*individual+.06*np.sin(tau*(u*31-v*9))-.12*crease-.25*pores+noise
grey=np.clip(.69+.26*height+.045*individual-.055*crease,0,1)
dx=(np.roll(height,-1,1)-np.roll(height,1,1))*1.15;dy=(np.roll(height,-1,0)-np.roll(height,1,0))*1.15;n=np.stack((-dx,dy,np.ones_like(dx)),axis=-1);n/=np.linalg.norm(n,axis=-1,keepdims=True)
for nm,a in [('hide_albedo',np.stack((grey,grey,grey),-1)),('hide_normal',.5+.5*n),('hide_rough',np.clip(.93-.26*border+.07*crease,0,1))]:Image.fromarray(np.uint8(a*255+.5)).save(out/(nm+'.png'))
