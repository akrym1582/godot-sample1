"""Optional offline regeneration. Pass a directory with the two CC0 files in README."""
from pathlib import Path
from hashlib import sha256
import sys
import gzip
import numpy as np

def source(name, digest):
    path = Path(sys.argv[1]) / name
    if sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(name)
    return path

base = source("base.obj", "8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c")
target = source("asian-female-young.target.gz", "ee17da733288434e5b6fa120497f1fa6e72bf7faad5d694b0431d7275139170d")
V=[];F=[]
for l in open(base):
 if l.startswith('v '):V.append(list(map(float,l.split()[1:])))
 if l.startswith('g '):g=l.split()[1]
 if l.startswith('f '):
  f=[int(x.split('/')[0])-1 for x in l.split()[1:]]
  if g=='body': F.append(f)
V=np.array(V);F=np.array(F)
for l in gzip.open(target):
 i,*d=l.split();V[int(i)]+=np.array(d,float)
F=F[V[F,1].min(1)>4.34]
I,F=np.unique(F,return_inverse=True)
F=F.reshape(-1,4)
F=np.vstack((F[:,[0,1,2]],F[:,[0,2,3]]))
X,Y,Z=V[I].T
x=abs(X)
P=np.array([X*.113,1.625+(Y-5.79)*.117,(Z-.55)*.115+.024*np.clip((5.23-Y)*1.6,0,1)*np.clip(1-Z,0,1)]).T
# Close lips, soften expression and taper neck to clothing collar.
u=Y-5.16
w=np.exp(-(x/.23)**4-(u/.167)**2)*np.clip((Z-1.02)*6,0,1)
P[:,1]+=w*(-.0021*np.tanh(u/.022)+.005*(x/.2)**2)
P[:,2]-=w*.0021
P[:,1]+=.39*(Y-5.79)*.117*np.exp(-((Y-5.79)/.113)**2-((x-.28)/.144)**4)*(Z>1.08)
blend=np.clip((4.91-Y)*2.4,0,1)
P[:,2]+=blend*.022
P[:,0]*=1-.44*blend
P[:,2]=P[:,2]*(1-.23*blend)
# Sculpt in metres, before normals, makeup and LOD construction.
# Shorten lower facial third, round chin and taper the mandibular angle.
ax = abs(P[:,0])
front = np.clip((P[:,2] + .012)/.052,0,1)
jaw = np.exp(-((P[:,1]-1.537)/.043)**2)
P[:,0] *= 1-.108*jaw*front
P[:,1] += .011*jaw*front
P[:,2] += front*(.003*jaw-.004*np.exp(-((Y-5.46)/.18)**2-(x/.13)**2))
# Expand orbital loop while keeping the tear duct and temples continuous.
orbit = np.exp(-((x-.278)/.20)**4-((Y-5.79)/.15)**2)*front
P[:,0] += .17*(x-.278)*.113*np.sign(X)*orbit
P[:,1] += (.0018*np.clip((x-.278)/.14,-1,1)+.25*(P[:,1]-1.625))*orbit
# Smooth per-vertex masks for lips, eyelids, cheek and ambient occlusion.
lip=np.clip(1.45-((Y-5.159)/.103)**2-(x/.207)**3,0,1)*(Z>1.266)
blush=np.exp(-((Y-5.56)/.15)**2-((x-.377)/.19)**2)*(Z>1.01)
eye=np.exp(-((Y-5.805)/.102)**2-((x-.278)/.14)**4)*(Z>1.105)
crease=np.exp(-((Y-5.16)/.022)**2-(x/.185)**4)*(Z>1.26)
N=np.zeros_like(P);a,b,c=P[F].transpose(1,0,2)
for i in range(3):np.add.at(N,F[:,i],np.cross(b-a,c-a))
N/=np.maximum(np.linalg.norm(N,axis=1)[:,None],1e-8)
assert N[Z.argmax(),2]>.5
C=np.array([lip,blush,eye,np.clip(.69*crease+.24*np.maximum(0,-N[:,1]),0,1)]).T
K=np.round(P/.016).astype(int)
_,J,R=np.unique(K,axis=0,return_index=True,return_inverse=True)
L=J[R.flatten()[F]]
L=L[(L!=np.roll(L,1,axis=1)).all(1)]
print(len(P),len(F),len(L))
with open("avatar/head.tres",'w') as out:
 print('[gd_resource type="Resource" load_steps=2 format=3]\n[ext_resource type="Script" path="res://avatar/head_data.gd" id="1"]\n[resource]\nscript = ExtResource("1")',file=out)
 for name,typ,arr in [('points','Vector3',P),('directions','Vector3',N),('makeup','Color',C),('near_faces','Int32',F[:,::-1]),('far_faces','Int32',L[:,::-1])]:
  print(name+' = Packed'+typ+'Array('+','.join(str(i) for i in arr.round(6).flatten())+')',file=out)
