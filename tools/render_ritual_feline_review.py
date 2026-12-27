"""Optional Blender studio review of the EXACT appended C2 morph geometry.
Run: blender -b --factory-startup --python tools/render_ritual_feline_review.py -- ASSET_DIR OUT_DIR
No generated/fetched cat images: imports the repository GLB's positions, indices,
UVs, original Fat and new anatomical shape deltas. Same view/lights per A/B.
This neutral art review approximates the game materials; Godot is the runtime proof.
"""
import bpy, math, sys, json, struct
from pathlib import Path
import numpy as np
from mathutils import Vector

args=sys.argv[sys.argv.index('--')+1:]
root=Path(args[0]);out=Path(args[1]);out.mkdir(parents=True,exist_ok=True)
b=(root/'c2_cat.glb').read_bytes(); ln=struct.unpack_from('<I',b,12)[0]; data=json.loads(b[20:20+ln]);buf=b[28+ln:]
DT={5126:'<f4',5125:'<u4',5123:'<u2',5122:'<i2',5121:'u1'}; W={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def acc(i):
 a=data['accessors'][i]; w=W[a['type']]
 if 'bufferView' in a:
  v=data['bufferViews'][a['bufferView']];dt=np.dtype(DT[a['componentType']]);o=v.get('byteOffset',0)+a.get('byteOffset',0);r=np.ndarray((a['count'],w),dtype=dt,buffer=buf,offset=o,strides=(v.get('byteStride',dt.itemsize*w),dt.itemsize)).copy()
 else:r=np.zeros((a['count'],w),dtype=DT[a['componentType']])
 if 'sparse' in a:
  s=a['sparse']; u=s['indices'];v=data['bufferViews'][u['bufferView']];ix=np.frombuffer(buf,dtype=DT[u['componentType']],offset=v.get('byteOffset',0)+u.get('byteOffset',0),count=s['count']);u=s['values'];v=data['bufferViews'][u['bufferView']];r[ix]=np.frombuffer(buf,dtype=DT[a['componentType']],offset=v.get('byteOffset',0)+u.get('byteOffset',0),count=s['count']*w).reshape(-1,w)
 return r

def rgb(hex):
 s=hex.lstrip('#');vals=[int(s[i:i+2],16)/255 for i in [0,2,4]]
 # Blender socket values are linear; authored palette hex is sRGB.
 return tuple(((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in vals)+(1.,)
PALETTES={
 'Normal':dict(fur=(.84,.80,.74,1),mark=(.86,.50,.22,1),patch=(.20,.19,.21,1),nose=rgb('503839'),ear=rgb('aa7e76'),iris=(.56,.74,.24,1),socks=(.93,.91,.86,1),muzzle=(.94,.92,.88,1),chest=(.93,.91,.86,1),rough=.84),
 'Fat':dict(fur=rgb('9d8fd6'),mark=rgb('6b5ba8'),patch=rgb('4f4380'),nose=rgb('49364a'),ear=rgb('8b6f93'),iris=rgb('ffd166'),socks=rgb('dcd3ff'),muzzle=rgb('e4dcff'),chest=rgb('d6cbff'),rough=.84),
 'Black':dict(fur=(.25,.24,.31,1),mark=(.34,.32,.42,1),patch=(.15,.14,.19,1),nose=rgb('312d38'),ear=rgb('68565e'),iris=rgb('ffe066'),socks=(.58,.56,.66,1),muzzle=(.62,.60,.70,1),chest=(.52,.50,.62,1),rough=.7),}

GROUNDED={
 'Normal':dict(fur=rgb('b79d83'),mark=rgb('a3673e'),patch=rgb('302b2a'),iris=rgb('8ca15c'),socks=rgb('cbbbab'),muzzle=rgb('d8c6b5'),chest=rgb('c5b29f')),
 'Fat':dict(fur=rgb('82738e'),mark=rgb('665d78'),patch=rgb('453c52'),iris=rgb('c9a35a'),socks=rgb('b8aebd'),muzzle=rgb('c4b8c5'),chest=rgb('afa4b7')),
 'Black':dict(mark=rgb('54505b'),patch=rgb('29272c'),socks=rgb('96909a'),muzzle=rgb('a49da5'),chest=rgb('88828d')),
}

bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
scene=bpy.context.scene
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=12;scene.cycles.use_denoising=False
scene.render.threads_mode='FIXED';scene.render.threads=2
scene.render.resolution_x=540;scene.render.resolution_y=480;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
world=bpy.data.worlds.new('Studio');scene.world=world;world.use_nodes=True;world.node_tree.nodes['Background'].inputs['Color'].default_value=(.045,.055,.10,1);world.node_tree.nodes['Background'].inputs['Strength'].default_value=.40

def simple_mat(name,c,rough=.85):
 m=bpy.data.materials.new(name);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=c;p.inputs['Roughness'].default_value=rough;return m
floor=simple_mat('Studio ash',(.075,.070,.095,1),.95)
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-.045));bpy.context.object.data.materials.append(floor)

def area(name,pos,energy,color,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=pos;o.rotation_euler=(Vector((0,0,3))-o.location).to_track_quat('-Z','Y').to_euler()
area('Warm broad key',(-6,-8,12),1200,(1.0,.83,.66),7)
area('Cold soft fill',(7,-3,9),820,(.66,.77,1.0),9)
area('Ritual back rim',(3,8,11),1050,(.58,.70,1.0),6)
cam_data=bpy.data.cameras.new('Studio camera');cam=bpy.data.objects.new('Studio camera',cam_data);scene.collection.objects.link(cam);scene.camera=cam;cam.data.type='ORTHO';cam.data.ortho_scale=12.4
cam.location=(7.6,-14,9.7);cam.rotation_euler=(Vector((0,0,3.8))-cam.location).to_track_quat('-Z','Y').to_euler()

mask=bpy.data.images.load(str(root/'c2_coat_mask.png'));mask.colorspace_settings.name='Non-Color'
detail=bpy.data.images.load(str(root/'ritual_feline_detail.png'));detail.colorspace_settings.name='Non-Color'

def material(name,p,new,eye):
 m=bpy.data.materials.new(name);m.use_nodes=True;nt=m.node_tree;n=nt.nodes;link=nt.links.new;bs=n.get('Principled BSDF');bs.inputs['Roughness'].default_value=.36 if eye else p['rough']
 def mix(a,b,f):
  x=n.new('ShaderNodeMixRGB');x.blend_type='MIX'
  for v,s in [(a,x.inputs[1]),(b,x.inputs[2]),(f,x.inputs[0])]:
   if hasattr(v,'is_output'):link(v,s)
   else:s.default_value=v
  return x.outputs[0]
 def sep(value):
  x=n.new('ShaderNodeSeparateColor');link(value,x.inputs[0]);return x.outputs
 def texture(image):
  x=n.new('ShaderNodeTexImage');x.image=image;return x.outputs['Color']
 def mul(sock,k):
  x=n.new('ShaderNodeMath');x.operation='MULTIPLY';link(sock,x.inputs[0]);x.inputs[1].default_value=k;return x.outputs[0]
 if not eye:
  ch=sep(texture(mask));c=mix(p['fur'],p['mark'],ch[0]);c=mix(c,p['patch'],ch[1]);z=n.new('ShaderNodeVertexColor');z.layer_name='Zones';channels=sep(z.outputs['Color'])
  c=mix(c,p['socks'],mul(channels[0],.55));c=mix(c,p['muzzle'],mul(channels[1],.55));c=mix(c,p['chest'],mul(channels[2],.42))
  if new:
   pig=sep(texture(detail));c=mix(c,p['ear'],mul(pig[1],.56));c=mix(c,p['nose'],mul(pig[0],.95))
  link(c,bs.inputs['Base Color'])
 else:
  # The same source eye UV2 plane, ellipse and colour boundary as the real
  # shader; eye catchlights come from the studio lamps, not a cartoon white dot.
  uv=n.new('ShaderNodeUVMap');uv.uv_map='EyePlane';sepv=n.new('ShaderNodeSeparateXYZ');link(uv.outputs[0],sepv.inputs[0]);
  def mathop(op,a,b=None):
   v=n.new('ShaderNodeMath');v.operation=op
   for val,s in [(a,v.inputs[0]),(b,v.inputs[1])] if b is not None else [(a,v.inputs[0])]:
    if hasattr(val,'is_output'):link(val,s)
    else:s.default_value=val
   return v.outputs[0]
  xx=mathop('SUBTRACT',mathop('MULTIPLY',sepv.outputs[0],2.),1.);yy=mathop('SUBTRACT',mathop('MULTIPLY',sepv.outputs[1],2.),1.)
  rr=mathop('SQRT',mathop('ADD',mathop('MULTIPLY',xx,xx),mathop('MULTIPLY',yy,yy)))
  iris=mathop('LESS_THAN',rr,.88 if new else .66)
  slit=.92 if new else .45;px=mathop('DIVIDE',xx,1.0-.7*slit);py=mathop('DIVIDE',yy,1.0+.25*slit)
  pr=mathop('SQRT',mathop('ADD',mathop('MULTIPLY',px,px),mathop('MULTIPLY',py,py)));pupil=mathop('LESS_THAN',pr,.30 if new else .26)
  c=mix(rgb('342822') if new else (.80,.78,.72,1),p['iris'],iris);c=mix(c,(.015,.013,.018,1),pupil);link(c,bs.inputs['Base Color'])
 return m

def cat(spec,new):
 objects=[];palette=dict(PALETTES[spec])
 if new:palette.update(GROUNDED[spec])
 for ix,mdef in enumerate(data['meshes']):
  prim=mdef['primitives'][0];a=prim['attributes'];pos=acc(a['POSITION']).copy();norm=acc(a['NORMAL']).copy();names=mdef.get('extras',{}).get('targetNames',[])
  for i,name in enumerate(names):
   if name=='fat' and spec=='Fat' or name=='ritual_feline' and new:
    pos+=acc(prim['targets'][i]['POSITION']);norm+=acc(prim['targets'][i]['NORMAL'])
  if spec=='Fat':pos*=np.array([1.32,.94,1.20]);norm/=np.array([1.32,.94,1.20])
  lift=2.8837304*(.94 if spec=='Fat' else 1.)
  verts=np.stack([pos[:,0],-pos[:,2],pos[:,1]+lift],axis=1);norm=np.stack([norm[:,0],-norm[:,2],norm[:,1]],axis=1);norm/=np.linalg.norm(norm,axis=1)[:,None]
  tris=acc(prim['indices']).reshape(-1,3).tolist();mesh=bpy.data.meshes.new(spec+str(ix));mesh.from_pydata(verts.tolist(),[],tris);mesh.update();
  for poly in mesh.polygons:poly.use_smooth=True
  try:mesh.normals_split_custom_set_from_vertices(norm.tolist())
  except Exception:pass
  for name,k in [('UVMap','TEXCOORD_0'),('EyePlane','TEXCOORD_1')]:
   if k not in a:continue
   coords=acc(a[k]);layer=mesh.uv_layers.new(name=name)
   for loop in mesh.loops:
    u,v=coords[loop.vertex_index];layer.data[loop.index].uv=(float(u),1-float(v))
  if 'COLOR_0' in a:
   c=acc(a['COLOR_0']).astype(float)/65535.;layer=mesh.color_attributes.new(name='Zones',type='FLOAT_COLOR',domain='POINT')
   for i,col in enumerate(c):layer.data[i].color=col.tolist()
  obj=bpy.data.objects.new(spec+str(ix),mesh);scene.collection.objects.link(obj);mesh.materials.append(material(spec+str(ix),palette,new,ix>0));objects.append(obj)
 return objects

for spec in PALETTES:
 for new in [False,True]:
  target=out/(spec.lower()+('_anatomy' if new else '_old')+'.png')
  if target.exists(): continue
  objects=cat(spec,new)
  scene.render.filepath=str(target)
  bpy.ops.render.render(write_still=True)
  for obj in objects:bpy.data.objects.remove(obj,do_unlink=True)
print('REVIEW COMPLETE',out)
