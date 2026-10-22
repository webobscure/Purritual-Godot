"""Read-only D13-A4 topology audit and D13-B surface-distance comparison.
blender --background --python tools/audit_feral_topology.py
"""
import bpy,bmesh,pathlib,json,math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=pathlib.Path(__file__).resolve().parents[1];OUT=ROOT/'assets/models/feral_animation/review'
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/models/enemy_concepts/source/feral_a4.blend'))
audit={}
for o in bpy.data.objects:
    if o.type!='MESH':continue
    m=o.data;m.calc_loop_triangles();bm=bmesh.new();bm.from_mesh(m);seen=set();comps=[]
    for v in bm.verts:
        if v in seen:continue
        todo=[v];seen.add(v);count=0
        while todo:
            a=todo.pop();count+=1
            for edge in a.link_edges:
                other=edge.other_vert(a)
                if other not in seen:seen.add(other);todo.append(other)
        comps.append(count)
    audit[o.name]={'vertices':len(m.vertices),'triangles':len(m.loop_triangles),'quads':sum(len(p.vertices)==4 for p in m.polygons),'components':sorted(comps,reverse=True),'nonmanifold_edges':sum(not e.is_manifold for e in bm.edges),'armature_modifiers':sum(x.type=='ARMATURE' for x in o.modifiers),'vertex_groups':len(o.vertex_groups)}
    bm.free()
source=bpy.data.objects['FR_Feral_Hide'].data
original=[v.co.copy() for v in source.vertices]
source_tree=BVHTree.FromPolygons(original,[list(p.vertices) for p in source.polygons])
(OUT/'topology_audit.json').write_text(json.dumps(audit,indent=2))
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/models/feral_animation/source/feral_d13b.blend'))
mesh=bpy.data.objects['D13B_Hide'].data;reduced=[v.co.copy() for v in mesh.vertices]
reduced_tree=BVHTree.FromPolygons(reduced,[list(p.vertices) for p in mesh.polygons])
distances=[source_tree.find_nearest(p)[3] for p in reduced]+[reduced_tree.find_nearest(p)[3] for p in original[::4]]
distances.sort()
def bounds(points):
    return [[min(p[i] for p in points) for i in range(3)],[max(p[i] for p in points) for i in range(3)]]
report={'method':'bidirectional nearest-surface distance; all reduced hide vertices and every fourth source hide vertex; not a silhouette pixel metric','samples':len(distances),'p95_m':distances[int(.95*len(distances))],'max_m':max(distances),'source_bounds_xyz':bounds(original),'prototype_bounds_xyz':bounds(reduced)}
(OUT/'surface_comparison.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
