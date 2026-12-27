#!/usr/bin/env python3
"""Pin the original, user-provided C2 rig and binary geometry before the new pilot morph.
This is a non-rendering integrity gate; actual Godot posed/receipt tests are separate.
"""
from pathlib import Path
import hashlib,json,struct
p=Path(__file__).resolve().parents[2]/'assets/models/cats/c2_cat/export/c2_cat.glb'
b=p.read_bytes();magic,version,total=struct.unpack_from('<4sII',b);assert magic==b'glTF' and version==2 and total==len(b)
ln,typ=struct.unpack_from('<I4s',b,12);assert typ==b'JSON';j=json.loads(b[20:20+ln]);size,typ=struct.unpack_from('<I4s',b,20+ln);assert typ==b'BIN\0';bin=b[28+ln:28+ln+size]
sha=lambda data:hashlib.sha256(data).hexdigest()
canonical=lambda v:sha(json.dumps(v,sort_keys=True,separators=(',',':')).encode())
checks=0
def check(label,ok):
 global checks
 checks+=1
 if not ok:raise AssertionError(label)
 print('[PASS]',label)
check('entire original C2 binary prefix including positions, weights, original Fat, inverse binds and animation values byte-identical',sha(bin[:1012448])=='b9223a26c4aef6f2568a68a154b6fd7b026a8dee53f0eda333612cd93b33541e')
for key,n,expected in [
 ('nodes',51,'dc619ae52102f2054c1fd94cc9279ed7d00fd769de105e517395c371f68c29f0'),('skins',1,'e02a21084f9a0efef0c9ef37c717c9bec8c1dcbf4ca7f67aea4a0f1c3e396821'),('animations',9,'761fdb69763d23005e968ffd922a17bee0ba2fe1fdecd331818a928d3d670235'),('materials',2,'539d80273aa1682755e40a1d91fcff1c3911386470afa73dfd6d1363b2072bbd')]:
 check(key+' exactly preserved',len(j[key])==n and canonical(j[key])==expected)
check('original accessors unchanged, six new dense morph position/normal accessors only',len(j['accessors'])==1298 and canonical(j['accessors'][:1292])=='715cd8f6ddf55975e53b0b490f96701b69c2a3d97eab7e5927a531205971c8c7')
check('original buffer views unchanged; six appended morph data blocks only',len(j['bufferViews'])==1300 and canonical(j['bufferViews'][:1294])=='69c506b303bb278037fbbd54145d4baa0c9b5a186547ce23518792cebbb63d2a')
meshes=j['meshes'];check('one Body and both original Eyes with zero-default reversible anatomical target',len(meshes)==3 and meshes[0]['extras']['targetNames']==['fat','ritual_feline'] and meshes[0]['weights']==[0,0] and all(m['extras']['targetNames']==['ritual_feline'] and m['weights']==[0] for m in meshes[1:]))
original_meshes=json.loads(json.dumps(meshes))
for i,m in enumerate(original_meshes):
 if i==0:
  m['weights'].pop()
  m['extras']['targetNames'].pop()
 else:
  m.pop('weights',None)
  m.pop('extras',None)
 for primitive in m['primitives']:
  primitive['targets'].pop()
  if not primitive['targets']:primitive.pop('targets')
check('all previously imported mesh topology, material slots, skin indices, UV and existing Fat targets exact',canonical(original_meshes)=='1aa5aa00b0bf51235412d203b7cad43ec92267ac590720a4ba53217a3972a7d3')
for m in meshes:
 for primitive in m['primitives']:
  count=j['accessors'][primitive['attributes']['POSITION']]['count'];target=primitive['targets'][-1]
  check(m['name']+' anatomical morph count matches entire original skin, no topology additions',all(j['accessors'][target[k]]['count']==count and j['accessors'][target[k]]['componentType']==5126 and j['accessors'][target[k]]['type']=='VEC3' for k in ('POSITION','NORMAL')))
print(f'checks: {checks}    failures: 0\nRESULT: ALL PASS')
