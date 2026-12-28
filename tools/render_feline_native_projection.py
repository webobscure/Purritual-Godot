#!/usr/bin/env python3
"""Offline raster review from actual Godot F5 posed world-to-screen vertices.

This is NOT a GPU screenshot. Geometry, skin deformation, poses, camera,
zoom, screen coordinates, original/new UV and per-corner values come from the
native scene capture. Approximate common dark floor and key/fill lighting
make the matched anatomy change readable without pretending to simulate all
Godot shadow/environment passes. Each source image is exactly 850x480.
Requires numpy, Pillow; no network or external art.
"""
from pathlib import Path
import argparse,json,math
import numpy as np
from PIL import Image,ImageDraw,ImageFont

def smooth(lo,hi,x):
 u=np.clip((x-lo)/(hi-lo),0,1);return u*u*(3-2*u)
def srgb_to_lin(c):return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def lin_to_srgb(c):
 c=np.clip(c,0,1);return np.where(c<=.0031308,12.92*c,1.055*c**(1/2.4)-.055)
def mix(a,b,t):return a*(1-t[...,None])+b*t[...,None]
def texture(im,uv):
 h,w=im.shape[:2];x=np.clip(uv[...,0],0,1)*(w-1);y=np.clip(uv[...,1],0,1)*(h-1);x0=np.floor(x).astype(int);y0=np.floor(y).astype(int);x1=np.minimum(x0+1,w-1);y1=np.minimum(y0+1,h-1);tx=x-x0;ty=y-y0
 return mix(mix(im[y0,x0],im[y0,x1],tx),mix(im[y1,x0],im[y1,x1],tx),ty)

def material(mesh,pal,uv,new,species,natural=False):
 if not mesh['cat'] or mesh['mesh']=='FelineWhiskers':
  return np.broadcast_to(np.array(mesh['color'][:3]),(*uv.shape[:-1],3))
 if mesh['mesh'].startswith('MushroomMantle'):
  # Actual distinct procedural accessory carries vertex-colour pigment.
  return lin_to_srgb(uv[...,4:7])*np.array(mesh['color'][:3])
 if mesh['mesh'].startswith('Eye'):
  q=uv[...,2:4]*2-1;q[...,1]*=-1;r=np.linalg.norm(q,axis=-1);front=1-smooth(.45,.55,uv[...,1]);ir=(.94 if natural else .88) if new else .66;pr=(.29 if natural else .30) if new else .26;slit=(.98 if natural else .92) if new else .45
  iris=(1-smooth(ir-.03,ir+.03,r))*front
  pupil=(1-smooth(pr-.03,pr+.03,np.linalg.norm(q/np.array([1-.7*slit,1+.25*slit]),axis=-1)))*front
  pigment=mix(np.array(pal['iris_inner']),np.array(pal['iris']),smooth(0,ir,r));pigment=mix(pigment,np.array([.06,.05,.04]),smooth(ir-.12,ir-.02,r)*.85)
  color=mix(np.array([.165,.118,.098] if natural else [.204,.157,.133]) if new else np.array([.80,.78,.72]),pigment,iris);return mix(color,np.array([.02,.02,.025]),pupil)
 source=ORANGE if species=='orange_cat' else COAT;m=texture(source,uv[...,:2]);d=texture(DETAIL,uv[...,:2]) if new else None
 if natural and new:
  shift=(1.8+1.3*d[...,2]);dx=np.stack([shift/source.shape[1],np.zeros_like(shift)],axis=-1);dy=np.stack([np.zeros_like(shift),shift/source.shape[0]],axis=-1);soft=(texture(source,uv[...,:2]+dx)+texture(source,uv[...,:2]-dx)+texture(source,uv[...,:2]+dy)+texture(source,uv[...,:2]-dy))*.25;m=.36*m+.64*soft;m=np.clip(m+(d[...,2]-.5)[...,None]*.62*4*m*(1-m),0,1)
 c=mix(np.array(pal['fur']),np.array(pal['marking']),m[...,0]);c=mix(c,np.array(pal['patch']),m[...,1])
 for name,col in [('socks',4),('muzzle',5),('chest',6)]:c=mix(c,np.array(pal[name][:3]),uv[...,col]*pal[name][3])
 if new:
  c=c*(1+(d[...,2]-.5)*(.46 if natural else .32))[...,None];c=mix(c,np.array(pal['ear']),d[...,1]*(.52 if natural else .56));c=mix(c,np.array(pal['nose']),d[...,0]*(.96 if natural else .95))
  if natural and d.shape[-1]>3:c=mix(c,np.array([.24,.19,.16]),d[...,3]*.76)
 return c

def render(row,new,output,S=3,detail=False,natural=False):
 width,height=850,480;variant='new' if new else 'old';bounds=np.concatenate([np.array(m[variant])[:,:2] for m in row['meshes']]);lo=np.maximum(np.floor(bounds.min(0)).astype(int)-9,[0,0]);hi=np.minimum(np.ceil(bounds.max(0)).astype(int)+10,[width,height]);
 # Render only the actor bounds at 3x antialias resolution, then combine with
 # the same approximate dark-floor field in a full native 850x480 image.
 ww,hh=(hi-lo)*S
 if min(ww,hh)<=0:raise ValueError('offscreen actor')
 image=np.zeros((hh,ww,3),float);alpha=np.zeros((hh,ww),float);depth=np.full((hh,ww),np.inf)
 for mesh in row['meshes']:
  if not new and mesh.get('art_only',False):continue
  v=np.asarray(mesh[variant],dtype=float);pix=(v[:,:2]-lo)*S;z=v[:,2];norm=v[:,3:6];uv=np.asarray(mesh['uv'],dtype=float);tri=np.asarray(mesh['triangles']).reshape(-1,3)
  # Vectorized triangle blocks: same perspective-correct barycentric
  # calculation with actual z-buffer, without allocating a Python meshgrid
  # for every tiny gameplay-scale triangle. No visibility approximation.
  for start in range(0,len(tri),256):
   t=tri[start:start+256];pts=pix[t];aa=pts[:,0];dd=pts[:,1]-aa;ee=pts[:,2]-aa;den=dd[:,0]*ee[:,1]-dd[:,1]*ee[:,0]
   lower=np.maximum(np.floor(pts.min(1)).astype(int),[0,0]);upper=np.minimum(np.ceil(pts.max(1)).astype(int),[ww-1,hh-1]);keep=(z[t]>0).all(1)&(np.abs(den)>1e-8)&(upper>=lower).all(1)
   if not keep.any():continue
   t=t[keep];aa=aa[keep];dd=dd[keep];ee=ee[keep];den=den[keep];lower=lower[keep];upper=upper[keep]
   span=(upper-lower+1).max(0);ox,oy=np.meshgrid(np.arange(span[0]),np.arange(span[1]));xx=lower[:,0,None]+ox.ravel()[None,:];yy=lower[:,1,None]+oy.ravel()[None,:]
   dx=xx+.5-aa[:,0,None];dy=yy+.5-aa[:,1,None]
   wb=(dx*ee[:,1,None]-dy*ee[:,0,None])/den[:,None];wc=(dd[:,0,None]*dy-dd[:,1,None]*dx)/den[:,None];wa=1-wb-wc
   inside=(xx<=upper[:,0,None])&(yy<=upper[:,1,None])&(wa>=-1e-7)&(wb>=-1e-7)&(wc>=-1e-7)
   ii,jj=np.nonzero(inside)
   if not len(ii):continue
   idx=t[ii];w=np.stack([wa[ii,jj],wb[ii,jj],wc[ii,jj]],axis=1);persp=w/z[idx];inverse=persp.sum(1);dep=1/np.maximum(inverse,1e-9);persp/=np.maximum(inverse[:,None],1e-9)
   x=xx[ii,jj];y=yy[ii,jj];flat=y*ww+x
   order=np.lexsort((dep,flat));f=flat[order];choice=order[np.r_[True,f[1:]!=f[:-1]]];choice=choice[dep[choice]<depth[y[choice],x[choice]]]
   if not len(choice):continue
   idx=idx[choice];persp=persp[choice];x=x[choice];y=y[choice];dep=dep[choice]
   vuv=np.einsum('ij,ijk->ik',persp,uv[idx]);nn=np.einsum('ij,ijk->ik',persp,norm[idx]);nn/=np.maximum(np.linalg.norm(nn,axis=-1)[:,None],1e-9)
   base=srgb_to_lin(np.clip(material(mesh,row['palettes'][int(new)],vuv,new,row['species'],natural),0,1))
   # Approximate the real clearing's cool moon (.5,.707,.5), fill and weak
   # warm pit reflection. This does not claim exact environment/shadows.
   moon=np.maximum(0,nn@np.array([.5,.7071,.5]));fill=np.maximum(0,nn@np.array([0,.5,.866]));ambient=np.array([.30,.31,.36]);direct=moon[:,None]*np.array([.62,.68,.82])+fill[:,None]*np.array([.18,.21,.30]);warm=np.maximum(0,nn@np.array([-.45,.68,-.58]))[:,None]*np.array([.12,.08,.04]);rgb=lin_to_srgb(base*(ambient+direct+warm))
   if mesh['cat'] and mesh['mesh'].startswith('Eye') and row['species'] in ('black_cat','ghost_cat'):rgb=np.clip(rgb*1.12,0,1)
   opacity=1.0
   if mesh['mesh']=='FelineWhiskers':opacity=mesh['color'][3]
   elif row['species']=='ghost_cat' and mesh['cat'] and not mesh['mesh'].startswith('Eye'):
    # Approximate the original solid-ghost Fresnel transparency for the
    # offline preview only; native gameplay uses its exact live shader.
    fres=(1-np.clip(nn@np.array([0.,.65,.76]),0,1))**2;opacity=.32+.58*fres
   image[y,x]=rgb;alpha[y,x]=opacity;depth[y,x]=dep
 rgba=np.concatenate([image,np.expand_dims(alpha,-1)],axis=-1);fg=Image.fromarray(np.round(np.clip(rgba,0,1)*255).astype('uint8'),'RGBA')
 if detail:
  # Re-rasterization at enlarged geometry scale, not a blurred upscale of
  # native gameplay pixels. Exact same native camera projection and pose.
  whole=np.concatenate([np.array(m[q])[:,:2] for m in row['meshes'] for q in ['old','new']]);center=(whole.min(0)+whole.max(0))*.5;size=np.array([28,22])*S;canvas=Image.new('RGBA',tuple(size),(34,39,40,255));at=np.round((lo-center)*S+size*.5).astype(int);canvas.alpha_composite(fg,tuple(at));canvas.convert('RGB').resize((560,440),Image.Resampling.LANCZOS).save(output);return canvas.convert('RGB').resize((560,440),Image.Resampling.LANCZOS)
 fg=fg.resize((int(ww/S),int(hh/S)),Image.Resampling.LANCZOS)
 # Quiet dark-floor native-size field. Gentle deterministic paper texture
 # is only to make tiny silhouettes legible; same exact field every pair.
 gy,gx=np.mgrid[:height,:width];shade=.96+.025*np.sin(gx*.018)+.025*np.sin(gy*.023);base=(np.array([34,39,40])[None,None,:]*shade[...,None]).astype('uint8');full=Image.fromarray(base,'RGB').convert('RGBA');full.alpha_composite(fg,tuple(lo));full.convert('RGB').save(output)
 return full.convert('RGB')

def fonts(size,bold=False):
 return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf' if bold else '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',size)

def compose(rows,images,out,species,paired=False):
 # Side-by-side pairs from the identical 850x480 projection. Every crop is
 # fitted at the same magnification for old/new; full native frames supplied.
 W,H=max(1800,34+len(species)*580+34),1810;sheet=Image.new('RGB',(W,H),(17,19,24));d=ImageDraw.Draw(sheet);white=(226,221,210);muted=(159,163,162);accent=(206,168,103)
 d.text((34,25),'PURRITUAL  /  ORDINARY CAT ANATOMY',font=fonts(35,True),fill=accent)
 d.text((34,74),'Actual F5 poses and 850×480 projection · same seed/setup, prior and refined captures' if paired else 'Exact Godot posed vertices and 850×480 projection · offline matched lighting / zoomed detail',font=fonts(21),fill=muted)
 # One exact native 850×480 pair at 1:1 (unzoomed), with a subtle outline
 # to locate the tiny carried cat. Below are enlarged matched pose crops.
 representative=next(r for r in rows if r['species']==species[0] and r['pose']=='carried')
 for i,img in enumerate(images[(species[0],'carried')]):
  x=35+i*865;y=128;sheet.paste(img,(x,y));d.text((x+10,y-24),'NATIVE 850×480 · '+('BEFORE' if i==0 else 'AFTER'),font=fonts(18,True),fill=muted if i==0 else accent)
  b=representative['old_bounds' if i==0 else 'new_bounds'];d.rectangle((x+b[0]-3,y+b[1]-3,x+b[0]+b[2]+3,y+b[1]+b[3]+3),outline=accent,width=1)
 names=[x.replace('_cat','').upper() for x in species];poses=['idle','flee','carried']; labels=['STANDING','FLEE CLIP','REAL CARRY'];cw=580;rh=360;x0=34;y0=675
 for ci,id in enumerate(species):d.text((x0+ci*cw+10,642),names[ci],font=fonts(23,True),fill=white)
 for ri,pose in enumerate(poses):
  for ci,id in enumerate(species):
   row=next(r for r in rows if r['species']==id and r['pose']==pose);pair=images[(id,pose)];x=x0+ci*cw;y=y0+ri*rh
   d.rounded_rectangle((x,y,x+cw-12,y+rh-12),radius=10,fill=(30,33,37),outline=(73,68,59),width=1)
   d.text((x+15,y+10),labels[ri],font=fonts(19,True),fill=white)
   b0=np.array(row['old_bounds']);b1=np.array(row['new_bounds']);low=np.minimum(b0[:2],b1[:2]);high=np.maximum(b0[:2]+b0[2:],b1[:2]+b1[2:]);center=(low+high)*.5
   # Carry context includes the cultist; same square crop and zoom for both.
   extent=52 if pose=='carried' else 32
   if pose=='carried':center[1]+=4
   edge=np.floor(center-extent/2).astype(int);box=(int(edge[0]),int(edge[1]),int(edge[0]+extent),int(edge[1]+extent))
   for side,img in enumerate(pair):
    xx=x+15+side*278;yimg=y+40;d.text((xx,yimg), 'BEFORE' if side==0 else 'AFTER',font=fonts(15,True),fill=muted if side==0 else accent)
    crop=img.crop(box).resize((256,256),Image.Resampling.NEAREST);sheet.paste(crop,(xx,yimg+23))
   d.text((x+15,y+rh-42),f'Native crop {extent}×{extent}px, matched {256/extent:.1f}× enlargement',font=fonts(15),fill=muted)
 d.text((34,H-38),'Separate genuine F5 captures; real carried pose/ghost hover may differ slightly. Approximate CPU lighting, not a GPU screenshot.' if paired else 'Geometry and animation captured in real F5; approximate CPU display, not a Godot GPU screenshot.',font=fonts(18),fill=muted)
 sheet.save(out)

if __name__=='__main__':
 ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('capture');ap.add_argument('asset_dir');ap.add_argument('out');ap.add_argument('--species',default='normal_cat,fat_cat,black_cat');ap.add_argument('--detail-review',action='store_true');args=ap.parse_args();root=Path(args.asset_dir);out=Path(args.out);out.mkdir(parents=True,exist_ok=True)
 COAT=np.asarray(Image.open(root/'c2_coat_mask.png').convert('RGB')).astype(float)/255;ORANGE=np.asarray(Image.open(root/'orange_tabby_mask.png').convert('RGB')).astype(float)/255;DETAIL=np.asarray(Image.open(root/'ritual_feline_detail.png').convert('RGB')).astype(float)/255
 data=json.loads(Path(args.capture).read_text());assert data['viewport']==[850,480] and len(data['rows'])%3==0
 species=args.species.split(',');rows=[r for r in data['rows'] if r['species'] in species];assert len(rows)==len(species)*3;images={}
 for row in rows:
  key=(row['species'],row['pose']);images[key]=[render(row,new,out/('_'.join(key)+('_after' if new else '_before')+'.png')) for new in [False,True]]
  print('rendered',key,flush=True)
 compose(rows,images,out/'feline-native-matched.png',species)
 if args.detail_review:
  w,h=1168,114+len(species)*480;sheet=Image.new('RGB',(w,h),(17,19,24));d=ImageDraw.Draw(sheet);d.text((24,20),'PURRITUAL / GROUNDED FELINE VARIANTS',font=fonts(28,True),fill=(206,168,103));d.text((25,62),'Actual native idle pose · enlarged geometry rasterization · approximate matched lighting',font=fonts(17),fill=(159,163,162))
  for i,species_id in enumerate(species):
   row=next(r for r in rows if r['species']==species_id and r['pose']=='idle');y=100+i*480;d.text((24,y),species_id.replace('_cat','').upper()+' / BEFORE',font=fonts(20,True),fill=(226,221,210));d.text((592,y),species_id.replace('_cat','').upper()+' / AFTER',font=fonts(20,True),fill=(206,168,103))
   for new in [False,True]:
    pic=render(row,new,out/(species_id+('_detail_after' if new else '_detail_before')+'.png'),S=24,detail=True);sheet.paste(pic,(24+int(new)*568,y+29))
  sheet.save(out/'feline-expanded-details.png')
