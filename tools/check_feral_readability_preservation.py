"""Read-only comparison of approved and B2 full-detail rest geometry and rig."""
import bpy,pathlib,hashlib,json,struct
ROOT=pathlib.Path(__file__).resolve().parents[1]
def signatures(path):
 bpy.ops.wm.open_mainfile(filepath=str(path));meshes={}
 for obj in bpy.data.objects:
  if obj.type!='MESH':continue
  h=hashlib.sha256()
  for vertex in obj.data.vertices:h.update(struct.pack('3d',*vertex.co))
  for face in obj.data.polygons:
   h.update(struct.pack('I',len(face.vertices)))
   for index in face.vertices:h.update(struct.pack('I',index))
  meshes[obj.name]={'vertices':len(obj.data.vertices),'polygons':len(obj.data.polygons),'rest_geometry_sha256':h.hexdigest()}
 arm=bpy.data.objects['FeralRig'];bones={b.name:{'parent':b.parent.name if b.parent else None,'matrix':list(v for row in b.matrix_local for v in row)} for b in arm.data.bones}
 return {'meshes':meshes,'bones':bones}
a=signatures(ROOT/'assets/models/feral_animation/source/feral_d13b.blend');b=signatures(ROOT/'assets/models/feral_readability/source/feral_d13b2.blend')
assert a==b,'Full-detail rest geometry or rig differs'
report={'result':'PASS','comparison':'D13-B approved source vs D13-B2 full detail','rest_geometry_and_skeleton_identical':True,**a}
(ROOT/'assets/models/feral_readability/review/geometry_preservation.json').write_text(json.dumps(report,indent=2));print('GEOMETRY_AND_RIG_IDENTICAL')
