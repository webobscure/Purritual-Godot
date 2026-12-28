#!/usr/bin/env python3
"""Compare independently captured prior/refined actual F5 meshes, all seven types.
The baseline and refined capture each use the same fixed seed and live pose
fixture; genuine carry contact and Ghost hover can differ. No pose transfer,
rescaling, synthetic gameplay or GPU screenshot claim. Actual native 850×480
projections and approximate matched offline lighting; enlarged detail raster
from same projected triangles, never invented high-res art.
"""
import argparse,json
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
import render_feline_native_projection as r

def load_textures(path):
 r.COAT=np.asarray(Image.open(path/'c2_coat_mask.png').convert('RGB')).astype(float)/255
 r.ORANGE=np.asarray(Image.open(path/'orange_tabby_mask.png').convert('RGB')).astype(float)/255
 r.DETAIL=np.asarray(Image.open(path/'ritual_feline_detail.png').convert('RGBA')).astype(float)/255

def main():
 ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('prior');ap.add_argument('current');ap.add_argument('prior_assets',type=Path);ap.add_argument('new_assets',type=Path);ap.add_argument('out',type=Path);a=ap.parse_args();a.out.mkdir(parents=True,exist_ok=True)
 old=json.loads(Path(a.prior).read_text());new=json.loads(Path(a.current).read_text());assert old['viewport']==new['viewport']==[850,480] and len(old['rows'])==len(new['rows'])==21
 pairs={};images={};details={};metrics=[];species=['normal_cat','fat_cat','black_cat','orange_cat','golden_cat','ghost_cat','mushroom_cat']
 for before,after in zip(old['rows'],new['rows']):
  key=(before['species'],before['pose']);assert key==(after['species'],after['pose']);a0=next(m for m in before['meshes'] if m['mesh']=='Body');a1=next(m for m in after['meshes'] if m['mesh']=='Body');assert len(a0['old'])==len(a1['old']);difference=np.linalg.norm(np.array(a0['old'])[:,:2]-np.array(a1['old'])[:,:2],axis=1);metrics.append({'species':key[0],'pose':key[1],'original_basis_max_delta_px':float(difference.max()),'rms_delta_px':float(np.sqrt(np.mean(difference**2)))})
  paired={**after,'old_bounds':before['new_bounds']};pairs[key]=paired;out=[]
  for side,row,assets in [(0,before,a.prior_assets),(1,after,a.new_assets)]:
   load_textures(assets);suffix='prior' if side==0 else 'refined';out.append(r.render(row,True,a.out/('_'.join(key)+f'_{suffix}.png'),natural=bool(side)))
   if key[1]=='idle':details[(key[0],side)]=r.render(row,True,a.out/(key[0]+f'_{suffix}_detail.png'),S=24,detail=True,natural=bool(side))
  images[key]=out;print(key,'old geometric basis delta',metrics[-1]['original_basis_max_delta_px'],flush=True)
 for i,group in enumerate([species[:3],species[3:]]):r.compose([pairs[k] for k in pairs if k[0] in group],images,a.out/f'native-group-{i+1}.png',group,paired=True)
 W,H=1168,114+len(species)*480;sheet=Image.new('RGB',(W,H),(17,19,24));d=ImageDraw.Draw(sheet);d.text((24,20),'PURRITUAL / REFINED FELINE ANATOMY',font=r.fonts(28,True),fill=(206,168,103));d.text((25,62),'Actual F5 idle poses · enlarged geometry rasterization · approximate matched lighting',font=r.fonts(16),fill=(159,163,162))
 for i,id in enumerate(species):
  y=100+i*480
  for side in [0,1]:
   x=24+side*568;d.text((x,y),id.replace('_cat','').upper()+' / '+('PRIOR' if side==0 else 'REFINED'),font=r.fonts(20,True),fill=(226,221,210) if side==0 else (206,168,103));sheet.paste(details[(id,side)],(x,y+29))
 sheet.save(a.out/'natural-seven-details.png');(a.out/'native-comparison-metrics.json').write_text(json.dumps(metrics,indent=2)+'\n')
if __name__=='__main__':main()
