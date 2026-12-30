"""Blender diagnostic only. Rebuild an inspectable, posed evaluation copy."""
from pathlib import Path
import sys
import json

import bpy
import numpy as np

root = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(root / "scripts"))
from cloth_contacts import pieces, LABELS
import wrap_pattern as pattern

log, frame, lod, destination = sys.argv[sys.argv.index("--")+1:]
assert lod in ("Traveler", "TravelFar")
out = Path(destination).resolve()
assert out.parent == root / "build" and out.suffix == ".blend" and not out.exists()
if log == "rest":
    m=np.tile(np.eye(4,3),(553,1,1))
else:
    line = next(s for s in Path(log).read_text().splitlines() if s.startswith("POSE "+frame+" "))
    m = np.array(json.loads(line.split(" ", 2)[2]))
assert m.shape in ((296,4,3),(392,4,3),(553,4,3),(557,4,3))
coat = len(m)>=392
full = len(m)>=553
guides,stitches=pattern.guides()

def bind_edit(name,i,point):
    return np.asarray(point)+guides.get(name,{}).get(str(i),[0,0,0,0])[:3]

def properties(obj,name,width):
    group=obj.vertex_groups.new(name="SoftPin")
    attr=obj.data.attributes.new("Unedited","FLOAT_VECTOR","POINT")
    for v in obj.data.vertices:
        edit=guides.get(name,{}).get(str(v.index),[0,0,0,0])
        x,y,z=v.co
        attr.data[v.index].vector=(x-edit[0],z-edit[1],-y-edit[2])
        if v.index>=width and edit[3]: group.add([v.index],edit[3],"REPLACE")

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
    q.append(np.append(bind_edit("Tube",i,p[:3]),1) @ m[80+i])
    if i>=24:
        j = i-23 if i%24==23 else i+1
        faces.append((i-24, i, j, j-24))
tube = surface("Cloth.Tube", q, faces, (.1,.8,.7,1))
tube.vertex_groups.new(name="WaistPin").add(list(range(24)), 1, 'REPLACE')
properties(tube,"Tube",24)
tube.display_type = "WIRE"
tube.show_in_front = True
if coat:
    # Same tapered six-column pockets as avatar/kosode.gd.
    for side in (0,1):
        points, quads = [], []
        for i in range(48):
            u, v = (i%6)/5, (i//6)/7
            y = (1.022-.156*u)*(1-v)+.546*v
            a = np.clip((.81-y)/.27,0,1)
            a = a*a*(3-2*a)
            if side==0:
                x, z = (.286+.046*u)*(1-v)+.359*v, -.068+.12*a+(.235-.171*a)*u
            else:
                x, z = -(.222+.098*u)*(1-v)-.353*v, -.225+.073*a+(.232-.174*a)*u
            points.append(np.append(bind_edit("Pocket."+"LR"[side],i,[x,y,z]),1) @ m[296+48*side+i])
            if i>=6 and i%6:
                quads.append((i-7,i-1,i,i-6))
        pocket = surface("Cloth.Pocket."+"LR"[side],points,quads,(.2,.75,1,1))
        pocket.vertex_groups.new(name="SeamPin").add(list(range(6)),1,'REPLACE')
        properties(pocket,"Pocket."+"LR"[side],6)
        pocket.display_type = "WIRE"
        pocket.show_in_front = True
if full:
    q = [np.append(point,1) @ m[392+i] for i,point in enumerate(pattern.pattern())]
    quads = [(i-22,i-21,i,i-1) for i in range(21,147) if i%21]
    body = surface("Cloth.Migoro",q[:147],quads,(1,.64,.18,1))
    body.display_type="WIRE"
    body.show_in_front=True
    body["bind_pattern"]=log=="rest"
    for name,ids in [('ObiPin',range(21)),('ShoulderPin',range(126,147)),
                     ('OkumiOuter',range(0,147,21)),('OkumiInner',range(20,147,21)),
                     ('BackCentre',range(10,147,21))]:
        body.vertex_groups.new(name=name).add(list(ids),1,'REPLACE')
    for side,indices in [('L',stitches[:2]),('R',stitches[2:])]:
        body.vertex_groups.new(name="Sodetsuke."+side).add(indices,1,"REPLACE")
    for i in [0,1]:
        cord = surface("Cloth.Himo."+"LR"[i],q[147+7*i:154+7*i],[],(.8,.4,.2,1))
        cord.data.edges.add(6)
        for j,e in enumerate(cord.data.edges): e.vertices=(j,j+1)
        cord.data.update()
        cord.vertex_groups.new(name="KnotPin").add([0],1,'REPLACE')
        cord.show_in_front=True
    names=json.loads((root/"build"/(lod+".glb.json")).read_text())
    for name,(slot,_,_) in names.items():
        if slot==0 and pattern.role(name) not in ("OTHER","BODY"):
            LABELS[name]={"COLLAR":"collar","UNDER":"under","TIE_L":"tieL","TIE_R":"tieR"}.get(pattern.role(name),name)

for k, side, p, tri, w, j in pieces(root/"avatar"/(lod+".glb"), True, True, coat, full):
    if not full and k not in ("sleeve","skirt","leg","weapon"):
        continue
    cloth=m
    if k=="sleeve" and len(m)==557:
        cloth=m.copy()
        cloth[[4,22,23,52]]=m[553:]
    xyz = np.einsum("ni,nijk,nj->nk",w,cloth[j],p)
    obj = surface(k+side,xyz,tri,(.08,.16,.4,1) if k=="skirt" else (.8,.5,.32,1))
    if full:
        for part,mask in [("WrapShare",j>=392),("PocketShare",(j>=296)&(j<392)),
                          ("PleatShare",(j>=80)&(j<296))]:
            influence=(w*mask).sum(1)
            if not influence.any(): continue
            group=obj.vertex_groups.new(name=part)
            for i in np.flatnonzero(influence>0):
                group.add([int(i)],float(influence[i]),'REPLACE')
        if k=="hips": surface("Kosode.FittedLining",xyz,tri,(.745,.716,.659,1))
        if k in ("arm","leg","hips","weapon"): obj.display_type="WIRE"
        if k=="sleeve": obj.name="Kosode.BodyAndSleeves"
    elif k=="sleeve":
        # Preview the boundary of the existing corrective controls. Keep
        # the continuous bodice attached until a new sewing line is authored.
        mask = np.isin(j,[52,53,55,56,58,59,60,61,67,68,69,70,76,77,78,79])
        if coat: mask = j>=296
        mobile = (mask*w).sum(1)
        group = obj.vertex_groups.new(name="GridShare" if coat else "ExistingSleeveControl")
        for i in np.flatnonzero(mobile>0):
            group.add([int(i)],float(mobile[i]),'REPLACE')
        obj.hide_set(not coat)
        print("SLEEVE control / all", int((mobile>0).sum()),len(p))
    if k=="leg":
        obj.display_type = "WIRE"
bpy.ops.wm.save_as_mainfile(filepath=str(out))
