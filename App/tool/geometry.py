"""Original geometry generator v1: barycentric subdivision and rigid rotations."""
import json, math
from pathlib import Path
root = Path(__file__).resolve().parents[1]
v = [(0,1,0),(-math.sqrt(2/3),-1/3,math.sqrt(2)/3),(math.sqrt(2/3),-1/3,math.sqrt(2)/3),(0,-1/3,-2*math.sqrt(2)/3)]
def cross(a,b): return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def rotate(p,a,t):
 c,s=math.cos(t),math.sin(t); k=cross(a,p)
 return [p[i]*c+k[i]*s+a[i]*dot(a,p)*(1-c) for i in range(3)]
cells=[]
for f in range(4):
 face=[i for i in range(4) if i!=f]
 # Face 3 is the front; all cell IDs follow the same barycentric convention.
 def point(i,j):
  b=[0]*4; b[face[0]]=3-i-j; b[face[1]]=i; b[face[2]]=j
  return b
 for i in range(3):
  for j in range(3-i):
   ts=[[point(i,j),point(i+1,j),point(i,j+1)]]
   if i+j<2: ts.append([point(i+1,j),point(i+1,j+1),point(i,j+1)])
   for t in ts:
    bc=[sum(p[k] for p in t) for k in range(4)]
    coords=[[sum(b[k]*v[k][d]/3 for k in range(4)) for d in range(3)] for b in t]
    cells.append(dict(face=f,bary=bc,points=coords))
perms=[]
for tip in [False,True]:
 for a in range(4):
  perm=list(range(36))
  for i,c in enumerate(cells):
   if c['bary'][a] < (7 if tip else 4): continue
   center=[sum(p[d] for p in c['points'])/3 for d in range(3)]
   dest=rotate(center,v[a],-2*math.pi/3)
   ds=[sum((dest[d]-sum(p[d] for p in x['points'])/3)**2 for d in range(3)) for x in cells]
   k=min(range(36),key=lambda k:ds[k]); assert ds[k]<1e-12
   perm[i]=k
  assert len(set(perm))==36
  perms.append(perm)
edges=[];axes=[];tips=[]
for a in range(4):
 axes.append([i for i,c in enumerate(cells) if c['bary'][a]==5])
 tips.append([i for i,c in enumerate(cells) if c['bary'][a]==7])
 for b in range(a+1,4): edges.append([i for i,c in enumerate(cells) if c['bary'][a]==4 and c['bary'][b]==4])
assert all(len(x)==2 for x in edges)
out=dict(vertices=v,cells=cells,perms=perms,edges=edges,axes=axes,tips=tips)
(root/'assets').mkdir(exist_ok=True)
(root/'assets'/'geometry.json').write_text(json.dumps(out,separators=(',',':')))
print('36 facets; 6 edges; 4 axes; 4 tips; bijective rigid rotations generated')
