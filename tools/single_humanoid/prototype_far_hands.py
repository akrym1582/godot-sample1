"""A staged Far-only prototype that retains the Near finger loops."""
import argparse
import json
from pathlib import Path
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit_anatomy import DIGITS, groups, hand_frame
from fit_body import RIG, points, weights
from graft_fit_hands import (align_cycle, best_seam_phase, bridge, cut_fitting,
                            fractions, game_patch, lerp_weights, reset_weights, sample)


def reduce_weights(data):
    return dict(sorted(data.items(),key=lambda item:-item[1])[:4])


def at(ring,arc,s,material):
    idx=min(len(ring)-1,max(0,int(np.searchsorted(arc,s,side="right")-1)))
    a,b=ring[idx],ring[(idx+1)%len(ring)]
    t=(s-arc[idx])/(arc[idx+1]-arc[idx])
    return a[material].lerp(b[material],t)


def stage(far,near,rig):
    names=[bone.name for bone in rig.data.bones]
    slots=[far.vertex_groups[name].index for name in names]
    joint={b.name:np.array(b.head_local) for b in rig.data.bones}
    xyz,weight=points(near),weights(near,names)
    graph=bmesh.new()
    graph.from_mesh(far.data)
    original_faces=len(graph.faces)
    layer=graph.verts.layers.deform.verify()
    color=graph.verts.layers.float_color["Paint"]
    norm=graph.verts.layers.float_vector["GameNormal"]
    source_id=graph.verts.layers.int["SourceVertexId"]
    affected=set()
    result={}
    for side in ("Left","Right"):
        wrist,_,radial,_=hand_frame(joint,side)
        axis=(Vector(wrist)-Vector(joint[side+"LowerArm"])).normalized()
        x=(Vector(radial)-axis*Vector(radial).dot(axis)).normalized()
        y=axis.cross(x)
        center=Vector(wrist)
        far_cut,near_cut=center-axis*.107,center-axis*.076
        gids=groups(names,side,("LowerArm","Hand",*DIGITS))
        allowed=[slots[i] for i in gids]
        local=[v for v in graph.verts if sum(v[layer].get(i,0.) for i in allowed)>.55
               and (v.co-center).dot(axis)>-.145]
        affected.update(v[source_id] for v in local)
        bmesh.ops.remove_doubles(graph,verts=local,dist=6e-5)
        low_ring,removed=cut_fitting(graph,layer,allowed,far_cut,axis)
        raw,raw_weights,raw_edge=game_patch(near,xyz,weight,gids,near_cut,axis,slots)
        raw_color=raw.verts.layers.float_color["Paint"]
        raw_norm=raw.verts.layers.float_vector["GameNormal"]
        graft={}
        editable=set(low_ring)
        for v in raw.verts:
            other=graph.verts.new(v.co)
            other[source_id]=-1
            other[color]=v[raw_color]
            other[norm]=v[raw_norm].normalized() if v[raw_norm].length>.1 else v.normal.normalized()
            reset_weights(other,layer,reduce_weights(dict(v[raw_weights].items())))
            graft[v]=other
            editable.add(other)
        copied=[]
        for face in raw.faces:
            f=graph.faces.new([graft[v] for v in face.verts])
            f.smooth=True
            copied.append(f)
        high_ring=[graft[v] for v in raw_edge]
        preserved=len(raw.faces)
        raw.free()
        low_ring=align_cycle(low_ring,far_cut,x,y,0.)
        high_ring=best_seam_phase(low_ring,align_cycle(high_ring,near_cut,x,y,0.),layer)
        ar,br=fractions(low_ring),fractions(high_ring)
        mid=[]
        for i in range(len(high_ring)):
            s=i/len(high_ring)
            a,wa=sample(low_ring,ar,layer,s)
            b,wb=sample(high_ring,br,layer,s)
            v=graph.verts.new(a.lerp(b,.5))
            v[source_id]=-1
            v[color]=at(low_ring,ar,s,color).lerp(at(high_ring,br,s,color),.5)
            v[norm]=at(low_ring,ar,s,norm).lerp(at(high_ring,br,s,norm),.5).normalized()
            reset_weights(v,layer,reduce_weights(lerp_weights(wa,wb,.5)))
            mid.append(v)
        bridge(graph,low_ring,mid)
        bridge(graph,mid,high_ring)
        touch={face for v in set(low_ring+high_ring+mid) for face in v.link_faces}
        bmesh.ops.recalc_face_normals(graph,faces=list(touch | set(copied)))
        bmesh.ops.triangulate(graph,faces=[f for f in touch | set(copied) if len(f.verts)>3])
        for v in editable:
            v[norm]=(v[norm] if v[norm].length>.5 else v.normal).normalized()
            reset_weights(v,layer,reduce_weights(dict(v[layer].items())))
        result[side]={"removed_far_faces":removed,"retained_near_hand_faces":preserved}
    graph.verts.ensure_lookup_table()
    for i,v in enumerate(graph.verts):
        if v[source_id] in affected or v[source_id]<0:
            old=v[layer]
            slot_layers=[graph.verts.layers.int[f"GameBindSlot{j}"] for j in range(4)]
            for j,key in enumerate(sorted(dict(old.items()),key=lambda x:-old[x])):
                v[slot_layers[j]]=slots.index(key)
        v[source_id]=i
    result["skin_faces"]=[original_faces,len(graph.faces)]
    graph.to_mesh(far.data)
    graph.free()
    far.data.update()
    return result


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("output",type=Path)
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    if args.output.exists():
        raise ValueError("Use a new staging file")
    result=stage(bpy.data.objects["03 | Far game surfaces • Skin"],
                 bpy.data.objects["02 | Near game surfaces • Skin"],bpy.data.objects[RIG])
    bpy.data.texts.new("Traveler • Staged Far hand experiment").write(json.dumps(result,indent=2))
    print("FAR_HAND_STUDY",json.dumps(result),flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output),compress=True)


if __name__=="__main__":
    main()
