"""Blender diagnostic only. Rebuild an inspectable, posed evaluation copy."""
from pathlib import Path
import sys
import json

import bpy
import numpy as np

root = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(root / "scripts"))
from cloth_contacts import pieces

log, frame, lod, destination = sys.argv[sys.argv.index("--")+1:]
assert lod in ("Traveler", "TravelFar")
out = Path(destination).resolve()
assert out.parent == root / "build" and out.suffix == ".blend" and not out.exists()
line = next(s for s in Path(log).read_text().splitlines() if s.startswith("POSE "+frame+" "))
m = np.array(json.loads(line.split(" ", 2)[2]))
assert m.shape == (296, 4, 3)
bpy.ops.wm.read_factory_settings(use_empty=True)


def surface(name, points, faces, color):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x,-z,y) for x,y,z in points], [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.color = color
    return obj


# Preserve the same UV wrap as the runtime. No duplicate endpoints.
q = []
faces = []
for i in range(216):
    v = (i//24)/8
    a = i%24*np.pi/12
    p = [-.013+(.169+.048*v)*np.sin(a), 1.006-.30*v, -.004+.014*v+(.122+.028*v)*np.cos(a), 1]
    q.append(p @ m[80+i])
    if i>=24:
        j = i-23 if i%24==23 else i+1
        faces.append((i-24, i, j, j-24))
tube = surface("Cloth.Tube", q, faces, (.1,.8,.7,1))
tube.vertex_groups.new(name="WaistPin").add(list(range(24)), 1, 'REPLACE')
tube.display_type = "WIRE"
tube.show_in_front = True
for k, side, p, tri, w, j in pieces(root/"avatar"/(lod+".glb"), True, True):
    if k not in ("sleeve","skirt","leg","weapon"):
        continue
    xyz = np.einsum("ni,nijk,nj->nk",w,m[j],p)
    obj = surface(k+side,xyz,tri,(.08,.16,.4,1) if k=="skirt" else (.8,.5,.32,1))
    if k=="sleeve":
        # Preview the boundary of the existing corrective controls. Keep
        # the continuous bodice attached until a new sewing line is authored.
        mask = np.isin(j,[52,53,55,56,58,59,60,61,67,68,69,70,76,77,78,79])
        mobile = (mask*w).sum(1)
        group = obj.vertex_groups.new(name="ExistingSleeveControl")
        for i in np.flatnonzero(mobile>0):
            group.add([int(i)],float(mobile[i]),'REPLACE')
        obj.hide_set(True)
        print("SLEEVE control / all", int((mobile>0).sum()),len(p))
    if k=="leg":
        obj.display_type = "WIRE"
bpy.ops.wm.save_as_mainfile(filepath=str(out))
