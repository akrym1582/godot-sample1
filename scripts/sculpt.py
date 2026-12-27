"""Blender 4.3 headless. Only the isolated hand is processed in Blender."""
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
    if line.startswith("f ") and group == "body":
        body.append([int(x.split("/")[0])-1 for x in line.split()[1:]])
v = np.array(verts)
for line in gzip.open(target):
    i, *d = line.split()
    v[int(i)] += np.array(d, float)

# Rotate the adult target's outstretched hand into the relaxed bind pose.
wrist = np.array([3.9506, .9398125, 1.49055])
axes = np.array([[.849835, .503985, .154204], [-.289972, .691422, -.661704],
                 [-.440109, .517625, .733736]])
p = (v-wrist) @ axes.T
faces = np.array(body)
faces = faces[((v[:, 0]>3.28) & (p[:, 1]<.645))[faces].all(axis=1)]
indices, faces = np.unique(faces, return_inverse=True)
p = p[indices]
x,y,z = p.T
x += .21*np.maximum(y,0) - .25*np.maximum(-y-.92,0)**2
p = p * [.103,.108,.098]
p[:, 2] -= .016*y
p += [.283,.826,.016]
assert len(p)<2000 and p[:, 1].min()>.64
mesh = bpy.data.meshes.new("Hand")
mesh.from_pydata(p.tolist(), [], faces.reshape(-1,4).tolist())
obj = bpy.data.objects.new("Hand",mesh)
bpy.context.collection.objects.link(obj)
mesh.update()
sub = obj.modifiers.new("Sculpt","SUBSURF")
sub.levels = 2
hi = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
bvh = BVHTree.FromPolygons([v.co for v in hi.vertices],[f.vertices[:] for f in hi.polygons])
normals = [bvh.find_nearest(v.co)[1][:] for v in mesh.vertices]
print("Hand high quads",len(hi.polygons))
obj.modifiers.remove(sub)
mesh.calc_loop_triangles()
tri = [t.vertices[:] for t in mesh.loop_triangles]
kd = KDTree(len(p))
for i, point in enumerate(p):
    kd.insert(point, i)
kd.balance()
dec = obj.modifiers.new("Distance","DECIMATE")
dec.ratio = .16
low = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
mapping = np.array([kd.find(v.co)[1] for v in low.vertices])
low.calc_loop_triangles()
far = mapping[np.array([t.vertices[:] for t in low.loop_triangles])]
far = far[(far!=np.roll(far,1,axis=1)).all(1)]
print("Hand vertices, triangles, far triangles",len(p),len(tri),len(far))
with open("avatar/hand.tres","w") as out:
    print('[gd_resource type="Resource" load_steps=2 format=3]\n[ext_resource type="Script" path="res://avatar/head_data.gd" id="1"]\n[resource]\nscript = ExtResource("1")',file=out)
    for key, kind, values in [('points','Vector3',p),('directions','Vector3',normals),
                              ('near_faces','Int32',tri),('far_faces','Int32',far)]:
        print(key+' = Packed'+kind+'Array('+','.join(str(i) for i in np.array(values).round(6).flatten())+')',file=out)
