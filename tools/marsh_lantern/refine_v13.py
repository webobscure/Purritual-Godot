"""Small non-destructive refinement of the project's archived V1.2 ferryman.

Re-sample the original drowned facial surface without changing its controls;
place shallow almond glints into the existing physical sockets. No new
external art or texture. Use exact V1.2 geometry readback as the coarse face
witness, so glints sit in front of both high and coarse skin surfaces.
"""
from pathlib import Path
import math,json,sys
import numpy as np
from math import sin,cos,pi
def C(s):return np.array([int(s[i:i+2],16)/255 for i in [0,2,4]],float)
DARK=C('121c1b');SKIN=C('868879')
def v(x):return np.asarray(x,float)
def add(a,p,c,uv=(0.,0.)):
 a['vertices'].append(np.round(p,6).tolist());a['colors'].append(np.clip(c,0,1).round(4).tolist()+[1.]);a['uv'].append([float(uv[0]),float(uv[1])]);return len(a['vertices'])-1
def face(a,i,j,k):
 p,q,r=[v(a['vertices'][x]) for x in [i,j,k]]
 if np.cross(r-p,q-p)[2]>0:j,k=k,j
 a['idx'].extend([i,j,k])
def quad(a,i,j,k,l):
 face(a,i,j,k);face(a,i,k,l)
def fresh():return dict(vertices=[],colors=[],uv=[],idx=[])
# Original V1.2 HollowMask authoring, identical control equations and colors.
n=28;rings=12
a=fresh();loops=[]
for k in range(rings+1):
 t=.015+.985*k/rings;loop=[]
 for j in range(n+1):
  angle=2*pi*j/n
  x=.123*t*cos(angle)*(1-.32*max(0,-sin(angle)));y=.200*t*sin(angle);z=-.288+.10*t**2
  h=.039*math.exp(-((x+.005)/.026)**2-((y+.015)/.066)**2)
  h+=.016*math.exp(-((x-.009)/.038)**2-((y+.063)/.028)**2)
  eye=np.exp(-((abs(x)-.051)/.032)**2-((y-.045)/.038)**2)
  cheek=np.exp(-((abs(x)-.076)/.028)**2-((y+.010)/.029)**2)
  brow=np.exp(-((abs(x)-.050)/.046)**2-((y-.091)/.026)**2)
  z+=.032*eye-.022*cheek-.012*brow-h;z+=.009*sin(18*x+20*y)
  co=SKIN*(.88+.20*brow+.16*cheek-.50*eye-.28*t)
  mouth=np.exp(-((y+.075-.018*x)/.007)**2)*np.exp(-(x/.065)**4)
  lip=np.exp(-((y+.061)/.016)**2)*np.exp(-(x/.043)**2)
  co=(co*(1-mouth*.83)+DARK*mouth*.35)*(1-.14*lip);z+=.007*mouth
  loop.append(add(a,[-.06+x,1.274+y,z],co))
 if k:
  for j in range(n):quad(a,loops[-1][j+1],loops[-1][j],loop[j],loop[j+1])
 loops.append(loop)
old=json.loads(Path(sys.argv[1]).read_text())['HollowMask']
def front_at(x,y,mesh):
 pts=np.asarray(mesh['vertices'])[np.asarray(mesh['idx']).reshape(-1,3)]
 A,B,C=pts[:,0],pts[:,1],pts[:,2];AB=B-A;AC=C-A;qx=x-A[:,0];qy=y-A[:,1]
 den=AB[:,0]*AC[:,1]-AB[:,1]*AC[:,0];den[np.abs(den)<1e-10]=np.nan
 i=(qx*AC[:,1]-qy*AC[:,0])/den;j=(AB[:,0]*qy-AB[:,1]*qx)/den
 ok=(i>=-.00001)&(j>=-.00001)&(i+j<=1.00001)
 if not np.any(ok):raise ValueError(f'not on original face at {x},{y}')
 return min((A[:,2]+i*AB[:,2]+j*AC[:,2])[ok].tolist())
def surface(x,y):return min(front_at(x,y,a),front_at(x,y,old))
result={'HollowMask':a,'eye_positions':{},'note':'refined original parametric face, no change to the original coarse vertices/indices; eyes shallow almond inlays'}
for side in [-1,1]:
 key=f'Eye{side}';q=fresh()
 x0=-.06+side*.051;y0=1.318;z0=surface(x0,y0)-.007
 result['eye_positions'][key]=[x0,y0,z0]
 # Two thin convex banks around a genuinely open dark pupil, not bubbles.
 # 6 longitudinal rows and 4 cross-samples: 60 triangles per eye.
 banks=[]
 for hand in [-1,1]:
  grid=[]
  for t in [-.93,-.62,-.25,.25,.62,.93]:
   row=[];roundness=math.sqrt(max(0.,1-t*t));outer=.0264*roundness;inner=.0029*roundness
   for u in [0.,.31,.69,1.]:
    local_x=hand*(inner+(outer-inner)*u);local_y=.0128*t*(1-.18*u)
    x=x0+local_x;y=y0+local_y
    z=surface(x,y)-.005-.0035*(1-u*u)*(1-t*t)
    # More colour in the iris around the pupil, dark limbus, no full white.
    pigment=C('b5dbce')*(1-.24*max(0,t))
    pigment=pigment*(1-u**2.0)+C('426c69')*(u**2.0)
    if abs(t)>.89:pigment*=.8
    row.append(add(q,[local_x,local_y,z-z0],pigment,(u,(t+1)/2)))
   grid.append(row)
  for i in range(len(grid)-1):
   for j in range(3):quad(q,grid[i][j],grid[i][j+1],grid[i+1][j+1],grid[i+1][j])
  banks.append(grid)
 # Retain exactly twelve coarse triangles at original eye LOD threshold.
 orig=q['idx'];q['idx']=[]
 for grid in banks:
  for i,j in [(0,2),(2,3),(3,5)]:quad(q,grid[i][0],grid[i][3],grid[j][3],grid[j][0])
 q['coarse_idx']=q['idx'];q['idx']=orig
 result[key]=q
print('near face',len(a['idx'])//3,'eyes',[(k,len(result[k]['idx'])//3,result['eye_positions'][k]) for k in ['Eye-1','Eye1']])
Path(sys.argv[2]).write_text(json.dumps(result,separators=(',',':')))
