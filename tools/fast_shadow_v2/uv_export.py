"""Export authored atlas coordinates based on surfaces, not figure/world position.
Face-first mapping per signed dominant facet; split at projection changes, copy
the same smooth vertex normals. Each surface sampled only in its guarded tile.
"""
import bpy,json,sys
from mathutils import Vector
from pathlib import Path
out=Path(sys.argv[sys.argv.index('--')+1]);bpy.ops.wm.open_mainfile(filepath=str(out/'fast_sculpt.blend'))
def gd(p):return tuple((p[0],p[2],-p[1]))
parts={}
for o in bpy.data.objects:
 if ' · ' not in o.name:continue
 key='slim/'+o.name.split(' · ',1)[0];m=o.data;m.calc_loop_triangles()
 row=parts.setdefault(key,{'p':[],'n':[],'c':[],'uv':[],'idx':[]});disp={}
 pos=[gd(v.co) for v in m.vertices]
 scale_y=.245 if '/upper/' in key or '/lower/' in key else 1
 coords=[(v[0],v[1]*scale_y,v[2]) for v in pos];mid=[(max(v[i] for v in coords)+min(v[i] for v in coords))*.5 for i in range(3)]
 style=o['style'];tile=1 if style=='cloth' else (2 if style=='leather' else (3 if style in ('ink','bone') else 0))
 tilesize=max(.165 if tile==0 else .19,max(max(v[i] for v in coords)-min(v[i] for v in coords) for i in range(3))*1.09)
 for tri in m.loop_triangles:
  nm=gd(tri.normal);axis=max(range(3),key=lambda j:abs(nm[j]));a,b=[(2,1),(0,2),(0,1)][axis];sign=-1 if nm[axis]<0 else 1
  for i in reversed(tri.vertices):
   d=(i,axis,sign)
   if d not in disp:
    disp[d]=len(row['p']);row['p'].append(pos[i]);n=gd(m.vertices[i].normal.normalized());row['n'].append(n if Vector(n).length>.98 else (0,1,0))
    c=m.color_attributes['GamePigment'].data[i].color_srgb;row['c'].append([c[0],c[1],c[2]])
    uv=(.5+sign*(coords[i][a]-mid[a])/tilesize,.5-(coords[i][b]-mid[b])/tilesize)
    row['uv'].append([((tile%2)+.025+.95*max(0,min(1,uv[0])))*.5,((tile//2)+.025+.95*max(0,min(1,uv[1])))*.5])
   row['idx'].append(disp[d])
with open(out/'fast_meshes.json','w') as f:json.dump(parts,f,separators=(',',':'))
print('Fast V2 atlas mesh totals',sum(len(r['idx'])//3 for r in parts.values()),'verts',sum(len(r['p']) for r in parts.values()))
