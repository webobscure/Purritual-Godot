"""Generate original tile atlas (ash skin, mended linen, binding leather, small facial surfaces)
No scans, photos, external textures or authored pixels. Godot + Cycles sample the same UV/PNG files.
"""
import numpy as np
from pathlib import Path
from PIL import Image
import sys
out=Path(sys.argv[1]);out.mkdir(exist_ok=True,parents=True)
N=256;rng=np.random.default_rng(4512)
yy,xx=np.mgrid[:N,:N];y=yy/N;x=xx/N;k=np.fft.fftfreq(N)*N;r=np.hypot(k[:,None],k[None,:])
def noise(freq):
 f=np.fft.ifft2(np.fft.fft2(rng.normal(size=(N,N)))*np.exp(-.5*((r-freq)/max(1,freq*.55))**2)).real
 return (f-f.mean())/f.std()
l,m,gr,h=noise(3.2),noise(10),noise(36),noise(73)
# Ash mottling, shallow pores and fine dried-skin breaks, not exaggerated painted scars.
lines=np.clip(1-abs(m+.49*l+.14*gr)*5.5,0,1)*np.clip(.60+.5*l,0,1)
pits=np.clip((gr+.42*h-.68)*.8,0,1)
sha=np.clip(.88+.058*l+.045*m+.046*gr-.178*lines-.137*pits,.42,1)
skin=np.stack((sha*(.98+.024*l),sha*(.97+.026*m),sha*(.94+.026*gr)),axis=-1)
dskin=.007*m+.004*gr-.013*pits-.018*lines
# linen weft twists around warp. Threads are broad enough to read as strands
# rather than uniform high-frequency screen noise; chips of ash settle in gaps.
warp=np.cos(2*np.pi*(25.0*x+.40*y+.095*m));weft=np.cos(2*np.pi*(22.0*y-.31*x+.105*l))
wc=np.tanh(2.4*(warp+weft*.38));fc=np.tanh(2.4*(weft-warp*.32))
over=np.sign(np.sin(2*np.pi*12.5*x)*np.sin(2*np.pi*11*y));weave=np.where(over>0,wc,fc)
holes=np.clip((l*.54+m*.37+.27*gr-.69)*1.2,0,1)
w=np.clip(.80+.105*weave+.047*m+.035*gr-.20*holes,.35,.99)
cloth=np.stack([w,w*.997,w*.972],axis=-1);dcloth=.026*weave-.034*holes+.005*gr
le=np.clip(.865+.067*l+.043*m+.045*gr-.12*lines,.42,.99)
leather=np.stack([le,le*.96,le*.915],axis=-1)
iv=np.clip(.94+.018*l+.015*m+.009*gr,.83,1);bone=np.stack([iv,iv,iv*.985],axis=-1)
def normal(d):
 dx=(np.roll(d,-1,1)-np.roll(d,1,1))*.5
 dy=(np.roll(d,-1,0)-np.roll(d,1,0))*.5
 z=np.stack([-dx*8,dy*8,np.ones_like(d)],axis=-1);z/=np.linalg.norm(z,axis=-1,keepdims=True)
 return z*.5+.5
def rough(v):return np.repeat(np.clip(v,0,1)[:,:,None],3,2)
def combine(a,b,c,d):return np.concatenate([np.concatenate([a,b],axis=1),np.concatenate([c,d],axis=1)],axis=0)
for suff,dat in [('albedo',combine(skin,cloth,leather,bone)),('normal',combine(normal(dskin),normal(dcloth),normal(.009*gr-.019*lines),normal(.002*m))),('rough',combine(rough(.82+.07*m),rough(.95+.02*gr),rough(.69+.07*m),rough(.59+.08*l)))]:
 Image.fromarray(np.uint8(np.round(np.clip(dat,0,1)*255))).save(out/('ash_'+suff+'.png'),optimize=True)
