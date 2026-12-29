"""Original Ash Slink: derived from own V1.1. +X right, +Y up, -Z muzzle (Godot).
Run Blender -b --python sculpt_v2.py -- prior_tiny_game.blend outputdir.
Dorsal keeled scutes, overlapping tendon sheaths, grafted brows & returning claws.
All features follow local game pivots. Export original per-role triangle arrays.
"""
import bpy, sys, json, math, random
from pathlib import Path
from mathutils import Vector,noise
from mathutils.bvhtree import BVHTree
from math import sin,cos,pi,exp
base,out=sys.argv[sys.argv.index('--')+1:];out=Path(out)
bpy.ops.wm.open_mainfile(filepath=base)
def bl(p):return Vector((p[0],-p[2],p[1]))
def gd(p):return Vector((p[0],p[2],-p[1]))
def setsel(o):bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def normals(o):
 setsel(o);bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT')
def simplify(o,target):
 if len(o.data.polygons)==0:return
 n=sum(len(p.vertices)-2 for p in o.data.polygons)
 if n<=target:return
 m=o.modifiers.new('Selective game decimation','DECIMATE');m.ratio=target/n;m.use_collapse_triangulate=True;setsel(o);bpy.ops.object.modifier_apply(modifier=m.name)
def mesh(name,verts,faces,style):
 m=bpy.data.meshes.new(name);m.from_pydata([bl(p) for p in verts],[],faces);m.update()
 o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o);o['style']=style
 for f in m.polygons:f.use_smooth=True
 return o
def tube(key,name,pts,wide,style,fac=6):
 pts=[Vector(p) for p in pts];vs=[];faces=[]
 for j,p in enumerate(pts):
  t=(pts[min(j+1,len(pts)-1)]-pts[max(j-1,0)]).normalized();g=Vector((1,0,0)) if abs(t.x)<.8 else Vector((0,0,1))
  a=(g-g.dot(t)*t).normalized();b=t.cross(a);wa,wb=wide[j]
  for k in range(fac):
   ang=k*2*pi/fac;vs.append(p+a*wa*cos(ang)+b*wb*sin(ang))
 for j in range(len(pts)-1):
  for k in range(fac):i=j*fac+k;nx=j*fac+(k+1)%fac;faces.append((i,nx,nx+fac,i+fac))
 faces.extend([tuple(reversed(range(fac))),tuple(range((len(pts)-1)*fac,len(pts)*fac))])
 return mesh(key+' · '+name,vs,faces,style)
def strand(key,name,pts,radii,style,fac=6):return tube(key,name,pts,[(r,r) for r in radii],style,fac)
def ridge(key,name,cn,axis,outward,L,W,H,style):
 # Overlapping organic keratin keel. Basal edge sinks completely into substrate.
 n=Vector(outward).normalized();t=Vector(axis);t=(t-n*t.dot(n)).normalized();u=t.cross(n).normalized();c=Vector(cn);vs=[]
 for along,width,high in [(-.54,.18,.04),(-.28,.96,.44),(.04,1.,1.),(.38,.49,.59),(.58,.05,.09)]:
  for side,rise in [(-1.,-.24),(-.50,.24),(0.,high),(.5,.4),(1.,-.24)]:
   vs.append(c+t*(along*L)+u*(side*W*width)+n*(H*rise-.0018))
 faces=[]
 for j in range(4):
  for k in range(4):
   i=j*5+k;faces.append((i,i+1,i+6,i+5))
 # render both sides through real closed dorsal wedge.
 faces.append(tuple([0,5,10,15,20,21,22,23,24,19,14,9,4,3,2,1]))
 return mesh(key+' · '+name,vs,faces,style)
body='body/1'
for o in list(bpy.data.objects):
 if ' · ' not in o.name: continue
 key,name=o.name.split(' · ',1)
 for v in o.data.vertices:
  p=gd(v.co);x,y,z=p
  if key==body:
   # Fuller fox-like muzzle, bent facial profile and narrowed temporal vault.
   if any(name.startswith(s) for s in ('Theft demon cranial','Mandibular edge','Short canine','Short cartilage fin','Swept cranial')):
    if name.startswith('Theft demon cranial'):
     # Beak extends past bony cheeks; vault is gently creased along the sagittal plane.
     front=max(0,min(1,(-z-.26)/.044));p.z-=front*.029;p.y-=front*.002
     if y>.769:p.y-=.005*max(0,(1-abs(x)/.048))
    if name.startswith('Mandibular') or name.startswith('Short canine'):p.z-=.015
    if name.startswith('Swept cranial'):
     f=max(0,min(1,(z+.17)/.21));p.y+=.030*f;p.z+=.072*f;p.x*=1+.17*f
   if 'fused ribcage' in name:
    # Under-shoulder slab becomes a narrow sinewy flank. Front sternum proud,
    # abdominal furrow shallow. This is actual silhouette geometry.
    p.x*=1-.10*exp(-((y-.535)/.062)**2)
    if z<.02:p.z-=.011*exp(-(x/.045)**2)*exp(-((y-.61)/.10)**2)
  if key.startswith('arm/'):
   # Fold blade-like hands forward from wrist, as if ready to close on a cat.
   f=max(0,min(1,(-y-.235)/.19));p.z-=.027*f;p.y+=.012*f
  v.co=bl(p)
 o.data.update()
 if 'fused ribcage' in name:simplify(o,1030)
 if 'Theft demon cranial' in name:simplify(o,870)
 if any(name.startswith(s) for s in ['Loaded thigh','Forearm tendon','Counterbalance tail','Achilles','Hock and','Lateral thigh','Planted toe','Grasping digit']):simplify(o,int(sum(len(p.vertices)-2 for p in o.data.polygons)*.73))
 # distinct local flesh vs keratin
 if 'Swept cranial horn' in name:o['style']='antler'
 if 'canine' in name or 'Hooked claw' in name or 'Worn talon' in name:o['style']='ivory'
torso=next(o for o in bpy.data.objects if 'fused ribcage' in o.name)
polys=[tuple(p.vertices) for p in torso.data.polygons];tree=BVHTree.FromPolygons([gd(v.co) for v in torso.data.vertices],polys)
def stab(x,y,front):
 z=-1 if front else 1;pt,nn,_,_=tree.ray_cast(Vector((x,y,z)),Vector((0,0,-z)),2)
 if pt is None: return None
 if nn.z*z<0:nn=-nn
 return pt,nn
# Front rib folds: true relief wraps the chest rather than painted parallel bars.
for s in [-1,1]:
 for j in range(4):
  pts=[]
  for u in [0,.28,.59,.84,1.]:
   x=s*(.024+(.071+j*.009)*u);y=.545+j*.033+.026*u-.027*sin(pi*u);hit=stab(x,y,True)
   if hit:pts.append(tuple(hit[0]+hit[1]*.0017))
  if len(pts)>=3:tube(body,'Costal fold',pts,[(.003,.003) if i in (0,len(pts)-1) else (.007,.0085) for i in range(len(pts))],'sinew',6)
 for j in range(3):
  hit=stab(s*(.055+.013*j),.668+.006*j,False)
  if hit:ridge(body,'Shoulder keel',hit[0],(s*.6,.5,-.4),hit[1],.083-.008*j,.013,.024,'keel')
 # Elongated brows sweep up from the nasal bridge; keep the eye plane forward of lids.
 tube(body,'Supraorbital horn',[(s*.011,.766,-.289),(s*.029,.770,-.283),(s*.055,.786,-.266),(s*.077,.785,-.244),(s*.089,.773,-.213)],[(.004,.003),(.010,.009),(.012,.012),(.011,.009),(.003,.003)],'keel',7)
 tube(body,'Cheek hook',[(s*.033,.733,-.286),(s*.055,.739,-.269),(s*.074,.746,-.248),(s*.083,.747,-.205),(s*.093,.746,-.178)],[(.004,.004),(.008,.010),(.009,.010),(.007,.007),(.001,.001)],'cartilage',6)
 # Back-facing tapered crest: dark bone, not blunt plugs. Membrane rib joins to head.
 tube(body,'Nuchal thorn',[(s*.072,.754,-.180),(s*.088,.769,-.144),(s*.119,.782,-.106),(s*.138,.783,-.067)],[(.015,.009),(.012,.008),(.007,.005),(.0006,.001)],'keel',6)
 strand(body,'Long pale fang',[(s*.035,.716,-.310),(s*.037,.705,-.320),(s*.039,.697,-.319),(s*.04,.692,-.313)],[.0053,.0045,.0029,.0007],'ivory',6)
 # Arm's outer edge feathers into a backward ragged spur. Actual shoulder/scapula-to-arm bridge.
 k='arm/%d'%s
 tube(k,'Deltoid attachment',[(s*-.060,.018,.024),(s*-.029,.022,.005),(0,.009,.006),(s*.021,-.035,.010)],[(.016,.016),(.040,.027),(.042,.035),(.021,.017)],'skin',7)
 tube(k,'Olecranon sickle',[(s*.052,-.125,.055),(s*.064,-.151,.070),(s*.076,-.182,.084),(s*.077,-.212,.082)],[(.017,.009),(.014,.011),(.008,.006),(.001,.001)],'keel',6)
 # Crescent patella joins thigh and shin at the existing two-link bend.
 ridge('upper/%d'%s,'Patellar sheath',(0,-.965,-.02),(0,1,-.002),(0,-.025,-1),.124,.022,.014,'cartilage')
# One broken row of narrow overlapping dorsal shields; attached at base, not spheres.
for j,(x,y) in enumerate([(0,.438),(-.003,.481),(.004,.529),(-.003,.583),(0,.628),(.004,.675),(0,.704)]):
 hit=stab(x,y,False)
 if hit:ridge(body,'Vertebral keel',hit[0],(.05,.70,-.58),hit[1],.066,.020,.023+j*.002,'keel')
# Organic tail taper with dorsal scutes; no changes to tail pivot.
for i,(x,y,z) in enumerate([(.011,-.055,.128),(.031,-.084,.204),(.052,-.106,.277),(.104,-.098,.360)]):
 ridge('tail/1','Tail scale',(x,y+.016,z),(.15,.06,1),(0,1,-.08),.055-i*.007,.013-i*.0015,.012-i*.001,'keel')
def N(p,f,off=(0,0,0)):return noise.noise(Vector(p)*f+Vector(off),noise_basis='PERLIN_ORIGINAL')
def mix(a,b,h):return [a[k]*(1-h)+b[k]*h for k in range(3)]
def clamp(x):return max(0.,min(1.,x))
def shade(key,name,st,p,n):
 x,y,z=p;q=p.copy()
 if key.startswith(('lower','upper')):q.y*=.245
 low=N(q,12,(2,6,9));med=N(q,48,(8,3,4));fine=N(q,160,(0,7,9))
 # A genuinely mottled mineral-olive/charcoal dorsal hide with lichen-grey
 # highlights. The old stock umber material is not retained anywhere.
 pale=(.53,.48,.39);dark=(.16,.205,.194);warm=(.40,.305,.247)
 h=clamp(.45+.96*low+.59*med+.18*fine+.14*n.y)
 col=mix(dark,pale,h);col=mix(col,warm,clamp(.18+.31*N(q,8,(7,5,1))-.1*n.y))
 if st in ('keel','antler','horn'):
  h=clamp(.31+.62*med+.26*fine+.19*n.y)
  col=mix((.10,.118,.123),(.52,.49,.412),h)
  if st=='antler':col=mix(col,(.70,.63,.49),clamp((q.z+.12)*3)*.65)
 if st in ('sinew','cartilage'):col=mix((.285,.217,.194),(.58,.49,.36),clamp(.51+.77*med+.33*low))
 if st=='ivory':col=mix((.42,.335,.245),(.79,.71,.54),clamp(.51+.75*med+.25*low))
 if st=='face':
  # Orbits remain black inside, forehead transitions towards cold bone.
  recess=exp(-((abs(x)-.042)/.028)**2-((y-.753)/.015)**2-((z+.258)/.045)**2)
  col=mix(col,(.055,.051,.043),recess*.93)
  scale=clamp((y-.75)*12+n.y*.21);col=mix(col,(.57,.52,.414),scale*.45)
 if 'Short cartilage fin' in name:col=mix(col,(.30,.204,.186),.44)
 return [clamp(c) for c in col]
data={}
for o in list(bpy.data.objects):
 if ' · ' not in o.name:continue
 key,name=o.name.split(' · ',1)
 # Selective final collapse over the entire actor rather than exceeding the
 # shared budget. Small eyes are independent static meshes and unaffected.
 original=sum(len(f.vertices)-2 for f in o.data.polygons)
 ratio=.91 if 'cranial sculpt' in name else (.63 if 'fused ribcage' in name else .79)
 if original>21:simplify(o,int(ratio*original))
 normals(o);m=o.data;m.calc_loop_triangles();row=data.setdefault('imp/'+key,{'p':[],'n':[],'c':[],'idx':[]});baseidx=len(row['p'])
 old=m.color_attributes.get('GamePigment')
 if old:m.color_attributes.remove(old)
 att=m.color_attributes.new(name='GamePigment',type='BYTE_COLOR',domain='POINT')
 for v in m.vertices:
  p=gd(v.co);n=gd(v.normal).normalized()
  if n.length<.9:n=Vector((0,1,0))
  col=shade(key,name,o.get('style','skin'),p,n);row['p'].append(list(p));row['n'].append(list(n));row['c'].append(col);att.data[v.index].color_srgb=(*col,1.)
 for tri in m.loop_triangles:row['idx'].extend(baseidx+tri.vertices[i] for i in (0,2,1))
print('Role total / per-part',sum(len(r['idx'])//3 for r in data.values()),{k:len(v['idx'])//3 for k,v in data.items()})
(out/'tiny_v2.json').write_text(json.dumps(data,separators=(',',':')));bpy.ops.wm.save_as_mainfile(filepath=str(out/'ash_slink.blend'))
