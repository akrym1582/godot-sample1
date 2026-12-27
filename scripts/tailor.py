"""Blender 4.3 headless. Fit only the CC0 clothing helper to the island rig."""
import gzip
import sys
from pathlib import Path
from hashlib import sha256

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree


def source(name, digest):
    path = Path(sys.argv[-1]) / name
    if sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(name)
    return path


base = source("base.obj", "8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c")
target = source("asian-female-young.target.gz", "ee17da733288434e5b6fa120497f1fa6e72bf7faad5d694b0431d7275139170d")
verts, body = [], []
for line in base.read_text().splitlines():
    if line.startswith("v "):
        verts.append(list(map(float, line.split()[1:])))
    if line.startswith("g "):
        group = line.split()[1]
    if line.startswith("f ") and group == "helper-tights":
        body.append([int(x.split("/")[0])-1 for x in line.split()[1:]])
v = np.array(verts)
for line in gzip.open(target):
    i, *d = line.split()
    v[int(i)] += np.array(d, float)


# Trim the garment inside collar, sash and cuffs. Work with the clothing
# template, not the body surface. Relax the arms from the diagonal rest pose.
faces = np.array(body)
faces = faces[((v[:,1]>.48)&(v[:,1]<4.61)&(abs(v[:,0])<3.53)&((abs(v[:,0])<1.65)|(v[:,1]>1.5)))[faces].all(axis=1)]
indices, faces = np.unique(faces, return_inverse=True)
faces = faces.reshape(-1,4)
p = v[indices]
def fit(p):
    x,y,z = p.T
    side = np.sign(x)
    x = abs(x)
    arm = np.clip((x-1.32+.15*(y-3))/.65,0,1)
    arm = arm*arm*(3-2*arm)
    along = .679*(x-1.44)-.734*(y-3.684)
    across = .734*(x-1.44)+.679*(y-3.684)
    # Slightly flared sleeves with oblique compression creases.
    phase = 14*along+2*across+z*1.8
    fold = .064*np.sin(phase)+.025*np.sin(phase*2)
    # Weight of the hanging cloth: slope the shoulder and avoid the pinched
    # elbow of the tight fitting template. Shape two tension folds at the seam.
    ease = .137+.028*along+fold*.083
    pull = np.exp(-((along-.73)/.62)**2)
    ease += pull*.009*np.sin(8*along-4*z+across)
    ax = .171+.039*along+across*ease
    ay = 1.367-.122*along+across*.026-.009*pull
    az = (z-.20)*ease-.006*along
    # Bridge the centre front, ease cloth around ribs, gather above the obi.
    bx = x*.116
    by = .941+.117*y
    bz = (z-.192)*.102
    front = np.clip((z-.7)*2,0,1)
    bz += .014*front*np.exp(-((y-2.94)/.68)**2-(x/.53)**2)
    crease = .006*np.sin(11*y+4*x+side)*np.exp(-((y-1.76)/.79)**2)
    # Diagonal tension from the sash toward each shoulder.
    fall = np.exp(-((y-2.18)/.92)**2)*np.clip(x/.56,0,1)
    tuck = np.sin(9*y-7*x+side*.66)
    bz += np.sign(bz)*(.005+crease+.008*fall*tuck)
    by += .009*fall*tuck
    bz *= np.clip(.79+.52*(by-1.04),.76,1.0)
    bx += np.minimum(1,x)*(.01+crease)
    return np.array([side*(bx*(1-arm)+ax*arm),by*(1-arm)+ay*arm,bz*(1-arm)+az*arm]).T

mesh = bpy.data.meshes.new('Cut')
mesh.from_pydata(p.tolist(), [], faces.tolist())
obj = bpy.data.objects.new('Form',mesh)
bpy.context.collection.objects.link(obj)
mesh.update()
sub = obj.modifiers.new("Ease","SUBSURF")
sub.levels = 1
smooth = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
source_points = np.array([v.co[:] for v in smooth.vertices])
p = fit(source_points)
# Turn the neck opening in under the standing collar, inside the bound edge.
insert = np.clip((p[:,1]-1.416)/.052,0,1)**2
p[:,1] -= insert*.025
p[:,[0,2]] *= (1-insert*.21)[:,None]
# Tag sleeves in the outstretched template, before arm and waist overlap.
# Inner elbow vertices can sit closer to the spine than a point on the belt.
side = np.abs(source_points[:,0])
arm = np.clip((side-1.37)/.50,0,1)
arm = arm*arm*(3-2*arm)
arm = np.where(source_points[:,1]<2.76,(side>1.68).astype(float),arm)
mask = np.stack([arm,np.zeros_like(arm),np.zeros_like(arm),np.ones_like(arm)],1)
faces = np.array([f.vertices[:] for f in smooth.polygons])
print('Bounds',p.min(0),p.max(0))
mesh = bpy.data.meshes.new("Haori")
mesh.from_pydata(p.tolist(), [], faces.reshape(-1,4).tolist())
obj = bpy.data.objects.new("Haori",mesh)
bpy.context.collection.objects.link(obj)
mesh.update()
sub = obj.modifiers.new("Sculpt","SUBSURF")
sub.levels = 2
hi = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
bvh = BVHTree.FromPolygons([v.co for v in hi.vertices],[f.vertices[:] for f in hi.polygons])
normals = [bvh.find_nearest(v.co)[1][:] for v in mesh.vertices]
print("Haori high quads",len(hi.polygons))
obj.modifiers.remove(sub)
mesh.calc_loop_triangles()
tri = [t.vertices[:][::-1] for t in mesh.loop_triangles]
kd = KDTree(len(p))
for i, point in enumerate(p):
    kd.insert(point, i)
kd.balance()
# Carry panel identity through edge collapse, even if folded cloth lies
# closer to a different panel than to its own original vertices.
mask_attr = mesh.attributes.new("panel", "FLOAT", "POINT")
mask_attr.data.foreach_set("value", arm.astype(np.float32))
dec = obj.modifiers.new("Distance","DECIMATE")
dec.ratio = .32
low = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
weights = low.attributes["panel"].data
mapping = np.array([min(kd.find_n(v.co, 16),
                        key=lambda hit: hit[2]+.12*abs(arm[hit[1]]-weights[v.index].value))[1]
                    for v in low.vertices])
low.calc_loop_triangles()
far = mapping[np.array([t.vertices[:] for t in low.loop_triangles])]
far = far[(far!=np.roll(far,1,axis=1)).all(1)][:,::-1]
# No low sleeve triangle may be attached to the waist, even after decimation.
for surface in (np.asarray(tri), far):
    below = surface[p[surface, 1].max(axis=1)<1.24]
    assert np.ptp(arm[below], axis=1).max()<.05
print("Haori vertices, triangles, far triangles",len(p),len(tri),len(far))
with open("avatar/haori.tres","w") as out:
    print('[gd_resource type="Resource" load_steps=2 format=3]\n[ext_resource type="Script" path="res://avatar/head_data.gd" id="1"]\n[resource]\nscript = ExtResource("1")',file=out)
    for key, kind, values in [('points','Vector3',p),('makeup','Color',mask),('directions','Vector3',normals),
                              ('near_faces','Int32',tri),('far_faces','Int32',far)]:
        print(key+' = Packed'+kind+'Array('+','.join(str(i) for i in np.array(values).round(6).flatten())+')',file=out)
