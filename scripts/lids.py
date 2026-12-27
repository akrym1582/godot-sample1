"""Blender 4.3.2, working from the game's pinned CC0 head. No plug-ins."""
from pathlib import Path
from hashlib import sha256
import bpy
import numpy as np

src = Path("avatar/head.tres").read_bytes()
assert sha256(src).hexdigest() == "0b6097e65e743095b9e3ce92a01447373d8f6f574600b0ae910949a81591e067"
def array(name):
    line = next(s for s in src.decode().splitlines() if s.startswith(name+" ="))
    return np.fromstring(line.split("(")[1][:-1], sep=",").reshape(-1,3)

p = array("points")
faces = array("near_faces").astype(int)
a,b = np.split(faces,2)
assert (a[:,0]==b[:,1]).all() and (a[:,2]==b[:,2]).all()
quads = np.column_stack([a[:,::-1],b[:,0]])
mesh = bpy.data.meshes.new("Continuous lids")
mesh.from_pydata(p.tolist(), [], quads.tolist())
mesh.update()
obj = bpy.data.objects.new("Portrait",mesh)
bpy.context.collection.objects.link(obj)
adj = [set() for _ in p]
for e in mesh.edges:
    i,j = e.vertices
    adj[i].add(j)
    adj[j].add(i)

def rings(first, out, count):
    # Walk opposite edges across the original quad strips from the lid rim.
    before = set()
    row = first
    for _ in range(count):
        assert len(set(row))==28
        yield row
        new = [out]
        for vertex in row[1:]:
            hit = (adj[new[-1]] & adj[vertex])-set(row)-set(new)
            assert len(hit)==1
            new.append(hit.pop())
        before,row = set(row),new
        out, = adj[row[0]] - before - set(row)

edge = np.zeros(len(p))
x,y,z = p.T.copy()
def field(cx,cy,w,h):
    return np.exp(-((abs(x)-cx)/w)**2-((y-cy)/h)**2)*np.clip((z-.034)/.03,0,1)
cheek = field(.043,1.602,.024,.017)
corner = field(.022,1.561,.012,.009)*(1+.18*np.sign(x))
blink = np.zeros_like(p)
warmth = np.zeros_like(p)
blink[:,1] = .00075*cheek+.00017*corner
warmth[:,1] = .0025*corner+.0019*cheek
warmth[:,0] = np.sign(x)*.0013*corner
warmth[:,2] = .00145*cheek-.0012*corner
first = [2240,2241,2294,2297,2300,2342,2303,2306,2309,2312,2293,3664,2290,2287,
         2284,2281,2276,2273,2270,3662,2267,2264,2261,2258,2255,2252,2249,2246]
for side in [-1,1]:
    rim = first if side==1 else [int(np.argmin(np.linalg.norm(p-q,axis=1))) for q in p[first]*[-1,1,1]]
    outer = list(rings(rim,3585 if side==1 else 1439,8))
    inner = list(rings(rim,4338 if side==1 else 2213,4))
    for j,row in list(enumerate(outer))+[(-k,r) for k,r in enumerate(inner) if k]:
        for i,v in enumerate(row):
            # Temporal and nasal corners stay pinned. Both lids travel to
            # the same curved seam, with a small overlap at full closure.
            angle = (i+7)*np.pi/14
            # Index 7 is nasal, 21 temporal.
            u = np.cos(angle)
            arch = 1-u*u
            upper = i<7 or i>21
            dx = .0312+.01485*u
            rise = .00148*u-.0002
            gap = (.00505+.00024*side-.00072*u if upper else -.00346)*arch
            target = rise+gap
            closed = rise-(.00212+(.00040 if upper else -.0004))*arch
            depth = .0814-.00455*u*u-.00215*u-.00225*u**6
            q = np.array([side*dx,1.6249+target,depth-23*target**2])
            if j<0:
                q[2] -= .0016
                weight = [1,.95,.52,.12][-j]
            else:
                q[2] += [0,.0004,.0001,-.0007,-.0003,0,0,0][j]
                weight = [1,.8,.58,.42,.27,.15,.07,.02][j]
            p[v] += weight*(q-p[v])
            follow = (1-.105*j)**2 if j>=0 else weight
            blink[v,1] = (closed-target)*follow+blink[v,1]*(1-follow)
            blink[v,2] = (23*(target*target-closed*closed)+.0004*arch)*follow
            warmth[v,1] = warmth[v,1]*(1-follow)+(.00014 if upper else .00052)*arch*follow
            if j in [-1,0,1,3]:
                edge[v] = ({-1:.7,0:1.,1:.29,3:.32}[j] if upper else .13)*(.25+.75*arch)
mesh.vertices.foreach_set('co',p.astype(np.float32).ravel())
mesh.update()
obj.shape_key_add(name="Basis")
def key(name, delta):
    layer = obj.shape_key_add(name=name)
    layer.data.foreach_set("co",(p+delta).astype(np.float32).ravel())
    return np.array([v.co[:] for v in layer.data])-p
blink = key("Close",blink)
warmth = key("Warmth",warmth)
normals = np.array([v.normal[:] for v in mesh.vertices])
ids = np.flatnonzero((np.linalg.norm(blink,axis=1)+np.linalg.norm(warmth,axis=1)>.00001)|(edge>0))
with open("avatar/sculpt.tres","w") as out:
    print('[gd_resource type="Resource" load_steps=2 format=3]\n[ext_resource type="Script" path="res://avatar/sculpt.gd" id="1"]\n[resource]\nscript = ExtResource("1")',file=out)
    for name,kind,data in [('ids','Int32',ids),('position','Vector3',p[ids]),('normal','Vector3',normals[ids]),
                           ('blink','Vector3',blink[ids]),('warmth','Vector3',warmth[ids]),('edge','Float32',edge[ids])]:
        print(name+' = Packed'+kind+'Array('+','.join(map(str,data.round(7).ravel()))+')',file=out)
print(len(ids),"affected vertices")
