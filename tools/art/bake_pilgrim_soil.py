"""Original 8 m tiling density plate. No photographs, licensed inputs or runtime RNG.
R: pine needles, bark and moss. G: still wet silt. B: split, limestone gravel.
Textures are height/density data, not a second decal or high-contrast normal map.
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter
from pathlib import Path
rng=np.random.default_rng(55019)
N=512
def band(radius):
    f=gaussian_filter(rng.normal(size=(N,N)), radius, mode='wrap')
    return np.clip((f-f.mean())/f.std(),-2.8,2.8)
fine,medium,wide=[band(r) for r in (.9,5,21)]
# The marks wrap over the tile boundaries; low-frequency moss breaks up repetitive flecks.
needles=Image.new("L",(N,N),128); d=ImageDraw.Draw(needles)
for i in range(4300):
    x,y=rng.integers(0,N,2)
    a=rng.uniform(-np.pi,np.pi) *.34+np.clip(wide[y,x],-2,2)
    length=rng.uniform(1,8); w=1 if i%7 else 2
    ex,ey=length*np.cos(a),length*np.sin(a)
    shade=int(rng.uniform(58,205))
    for ox in (-N,0,N):
        for oy in (-N,0,N):d.line((x+ox,y+oy,x+ox+ex,y+oy+ey),fill=shade,width=w)
leaf=(np.asarray(needles,dtype=np.float64)-128)/60
forest=.50+.07*wide+.045*medium+.036*fine+.21*leaf
wet=.50+.075*band(12)+.06*band(3.2)+.018*fine
stone=.50+.13*np.abs(band(1.7))-.11+.065*band(5)+.033*medium
out=Path(__file__).resolve().parents[2]/'assets/environment/pilgrim/soil_grain.png'
out.parent.mkdir(parents=True,exist_ok=True)
Image.fromarray(np.uint8(np.clip(np.stack([forest,wet,stone],axis=-1),0,1)*255)).save(out,optimize=True)

# The arena uses a native StandardMaterial3D so static batches stay together. Its
# albedo must be neutral (the packed RGB data above is not a colour image).
chalk=np.uint8(np.clip(.72+.13*(stone-.5)+.22*(forest-.5)+.045*wide,.50,.92)*255)
Image.fromarray(chalk).resize((256,256),Image.Resampling.LANCZOS).save(out.with_name('arena_chalk.png'),optimize=True)
