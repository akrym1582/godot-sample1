"""Attach the intact, weighted Near game hands to a closed fitting body.

The approved render meshes, bind and actions are inputs only. The two
transition rings are on the forearm, clear of the palm and wrist bend.
"""
import argparse
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector
import numpy as np
from scipy.sparse import csr_matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_anatomy import DIGITS, groups, hand_frame, smoothstep
from fit_body import BODY, RIG, points, topology, weights


def reset_weights(vertex, layer, data):
    group = vertex[layer]
    group.clear()
    total = sum(data.values())
    if total <= 0:
        raise ValueError("Unweighted sewn forearm vertex")
    for index, value in data.items():
        if value > 0:
            group[index] = value/total


def lerp_weights(a, b, amount):
    return {i:(1-amount)*a.get(i,0.) + amount*b.get(i,0.) for i in a.keys() | b.keys()}


def boundary_cycle(edges):
    connections = {}
    for edge in edges:
        a, b = edge.verts
        connections.setdefault(a,[]).append(b)
        connections.setdefault(b,[]).append(a)
    if not connections or any(len(group)!=2 for group in connections.values()):
        raise ValueError("Forearm cut is not a simple closed ring")
    first = next(iter(connections))
    cycle = [first]
    last, node = first, connections[first][0]
    while node != first:
        cycle.append(node)
        if len(cycle) > len(connections):
            raise ValueError("Invalid forearm boundary")
        last, node = node, next(v for v in connections[node] if v != last)
    if len(cycle) != len(connections):
        raise ValueError("More than one forearm opening")
    return cycle


def lateral(vertex, center, x, y):
    return ((vertex.co-center).dot(x),(vertex.co-center).dot(y))


def align_cycle(cycle, center, x, y, phase):
    flat = [lateral(v,center,x,y) for v in cycle]
    cross = sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(flat,flat[1:]+flat[:1]))
    if cross < 0:
        cycle = cycle[::-1]
        flat = flat[::-1]
    start = min(range(len(flat)),key=lambda i:abs(math.remainder(math.atan2(flat[i][1],flat[i][0])-phase,math.tau)))
    return cycle[start:]+cycle[:start]


def cut_fitting(graph, layer, allowed, center, axis):
    scope = [face for face in graph.faces if
             all(sum(v[layer].get(i,0.) for i in allowed) > .27 for v in face.verts)
             and min((v.co-center).dot(axis) for v in face.verts) <= 0
             and max((v.co-center).dot(axis) for v in face.verts) >= 0]
    if not scope:
        raise ValueError("No fitting forearm faces cross the seam")
    crossing = set(scope)
    crossing.update(e for f in scope for e in f.edges)
    crossing.update(v for f in scope for v in f.verts)
    cut = bmesh.ops.bisect_plane(graph,geom=list(crossing),dist=2e-7,
                               plane_co=center,plane_no=axis)["geom_cut"]
    edge_set = {e for e in cut if isinstance(e,bmesh.types.BMEdge)}
    ring = boundary_cycle(edge_set)
    face = max((f for e in edge_set for f in e.link_faces),
               key=lambda f:(f.calc_center_median()-center).dot(axis))
    if (face.calc_center_median()-center).dot(axis) <= 0:
        raise ValueError("Distal side of the fit cut was not found")
    distal, pending = {face}, [face]
    while pending:
        for edge in pending.pop().edges:
            if edge in edge_set:
                continue
            for neighbor in edge.link_faces:
                if neighbor not in distal:
                    distal.add(neighbor)
                    pending.append(neighbor)
    if len(distal) > len(graph.faces)*.13:
        raise ValueError("Forearm cut would remove unrelated fitting surfaces")
    bmesh.ops.delete(graph,geom=list(distal),context="FACES")
    if any(not e.is_valid or not e.is_boundary for e in edge_set):
        raise ValueError("Cut did not leave a fitting-side boundary")
    return ring,len(distal)


def game_patch(skin, skin_xyz, skin_weight, allowed, center, axis, destinations):
    old = bmesh.new()
    deform = old.verts.layers.deform.verify()
    visible = skin_weight[:,allowed].sum(axis=1)>.35
    color=old.verts.layers.float_color.new("Paint")
    norms=old.verts.layers.float_vector.new("GameNormal")
    skin_paint=skin.data.color_attributes["Paint"].data
    skin_normals=skin.data.attributes["GameNormal"].data
    vertices = {i:old.verts.new(row.tolist()) for i,row in enumerate(skin_xyz) if visible[i]}
    for index, vertex in vertices.items():
        row = skin_weight[index]
        vertex[color]=skin_paint[index].color
        vertex[norms]=skin_normals[index].vector
        reset_weights(vertex,deform,{destinations[j]:float(row[j]) for j in np.flatnonzero(row)})
    for face in skin.data.polygons:
        if all(i in vertices for i in face.vertices):
            old.faces.new([vertices[i] for i in face.vertices])
    bmesh.ops.remove_doubles(old,verts=list(old.verts),dist=6e-5)
    bmesh.ops.bisect_plane(old,geom=list(old.verts)+list(old.edges)+list(old.faces),dist=2e-7,
                           plane_co=center,plane_no=axis,clear_inner=True)
    boundary = [e for e in old.edges if e.is_boundary]
    if not all(abs((v.co-center).dot(axis))<1e-5 for e in boundary for v in e.verts):
        raise ValueError("The game hand has an opening besides the forearm cut")
    cycle = boundary_cycle(boundary)
    if any(not v.link_faces for v in old.verts):
        raise ValueError("Unexpected loose vertices in the preserved hand")
    return old,deform,cycle


def fractions(ring):
    distances = [(b.co-a.co).length for a,b in zip(ring,ring[1:]+ring[:1])]
    total = sum(distances)
    return [0., *np.cumsum(distances)/total]


def best_seam_phase(a,b,layer):
    """Avoid clocking a circular seam by an eccentric anatomical origin."""
    a_arc=fractions(a)
    samples=np.linspace(0.,1.,48,endpoint=False)
    target=np.array([sample(a,a_arc,layer,s)[0] for s in samples])
    best=b
    error=math.inf
    for end in range(len(b)):
        phase=b[end:]+b[:end]
        arc=fractions(phase)
        xyz=np.array([sample(phase,arc,layer,s)[0] for s in samples])
        cost=np.sum((xyz-target)**2)
        if cost<error:
            error,best=cost,phase
    return best

def sample(ring, arc, layer, s):
    i = min(len(ring)-1,max(0,int(np.searchsorted(arc,s,side="right")-1)))
    a,b = ring[i],ring[(i+1)%len(ring)]
    t = (s-arc[i])/(arc[i+1]-arc[i])
    return a.co.lerp(b.co,t),lerp_weights(dict(a[layer].items()),dict(b[layer].items()),t)


def bridge(graph, x, y):
    x_arc,y_arc = fractions(x),fractions(y)
    i=j=0
    while i<len(x) or j<len(y):
        xnext=x_arc[i+1] if i<len(x) else math.inf
        ynext=y_arc[j+1] if j<len(y) else math.inf
        a,b=x[i%len(x)],y[j%len(y)]
        if abs(xnext-ynext) < 1e-7:
            graph.faces.new((a,x[(i+1)%len(x)],y[(j+1)%len(y)],b))
            i+=1
            j+=1
        elif xnext < ynext:
            graph.faces.new((a,x[(i+1)%len(x)],b))
            i+=1
        else:
            graph.faces.new((a,y[(j+1)%len(y)],b))
            j+=1


def soften_finger_weights(obj, canonical):
    """Smooth only along a digit's connected loops in the fitting copy."""
    ownership=weights(obj,canonical)
    digit_groups=[groups(canonical,side,(digit,)) for side in ("Left","Right") for digit in DIGITS]
    membership=np.column_stack([ownership[:,group].sum(axis=1) for group in digit_groups])
    dominant=membership.argmax(axis=1)
    active=membership.max(axis=1)>.4
    edges=np.array([edge.vertices[:] for edge in obj.data.edges])
    valid=active[edges].all(1)&(dominant[edges[:,0]]==dominant[edges[:,1]])
    a,b=np.concatenate((edges[valid],edges[valid,::-1])).T
    count=np.bincount(a,minlength=len(ownership))
    operator=csr_matrix((1/count[a],(a,b)),shape=(len(ownership),len(ownership)))
    selected=count>0
    for _ in range(2):
        ownership[selected]=.55*ownership[selected]+.45*(operator@ownership)[selected]
    for i in np.flatnonzero(selected):
        row=ownership[i]
        row[row<1e-5]=0
        row/=row.sum()
        for assignment in tuple(obj.data.vertices[i].groups):
            obj.vertex_groups[assignment.group].remove([int(i)])
        for index in np.flatnonzero(row):
            obj.vertex_groups[canonical[index]].add([int(i)],float(row[index]),"REPLACE")
    obj.data.update()
    return int(selected.sum())


def relax_fitting_contours(obj, rig, names):
    """Remove ridges at the shoulder and high hip without scaling the body."""
    shape=points(obj)
    ownership=weights(obj,names)
    z=shape[:,2]
    edges=np.array([edge.vertices[:] for edge in obj.data.edges])
    a,b=np.concatenate((edges,edges[:,::-1])).T
    neighbor=csr_matrix((1/np.bincount(a)[a],(a,b)),shape=(len(shape),len(shape)))
    arm_groups=[i for i,n in enumerate(names) if n.endswith(("LowerArm","UpperArm","Hand"))
                or any(digit in n for digit in DIGITS)]
    shoulders=(smoothstep(z,1.29,1.355)*(1-smoothstep(z,1.426,1.5))
               *smoothstep(abs(shape[:,0]),.063,.115))
    pelvis=(smoothstep(z,.910,.982)*(1-smoothstep(z,1.076,1.153))
            *(1-smoothstep(abs(shape[:,0]),.17,.205))*(1-ownership[:,arm_groups].sum(axis=1)))
    for side in ("Left","Right"):
        center=np.array(rig.data.bones[side+"UpperArm"].head_local)
        axis=np.array(rig.data.bones[side+"LowerArm"].head_local)-center
        travel=(shape-center)@axis/(axis@axis)
        support=.65*ownership[:,names.index(side+"UpperArm")] * smoothstep(travel,.04,.14)*(1-smoothstep(travel,.62,.88))
        shoulders=np.maximum(shoulders,support)
    mix=np.maximum(pelvis,shoulders)[:,None]
    eased=shape.copy()
    for _ in range(13):
        eased += .55*mix*(neighbor@eased-eased)
        eased -= .43*mix*(neighbor@eased-eased)
    shift=eased-shape
    shift *= np.minimum(1,.003/np.maximum(1e-10,np.linalg.norm(shift,axis=1)))[:,None]
    obj.data.vertices.foreach_set("co",(shape+shift).astype(np.float32).ravel())
    obj.data.update()


def graft(obj, skin, rig, fit_offset=.107, game_offset=.076):
    canonical = [b.name for b in rig.data.bones]
    for group in skin.vertex_groups:
        if group.name in canonical and obj.vertex_groups.get(group.name) is None:
            obj.vertex_groups.new(name=group.name)
    destinations = [obj.vertex_groups[name].index for name in canonical]
    joint = {b.name:np.array(b.head_local) for b in rig.data.bones}
    xyz, weight = points(skin), weights(skin,canonical)
    graph=bmesh.new()
    graph.from_mesh(obj.data)
    layer=graph.verts.layers.deform.verify()
    result={}
    for side in ("Left","Right"):
        wrist,_,radial,_=hand_frame(joint,side)
        axis=(Vector(wrist)-Vector(joint[side+"LowerArm"])).normalized()
        x=(Vector(radial)-axis*Vector(radial).dot(axis)).normalized()
        y=axis.cross(x)
        center=Vector(wrist)
        fit_cut,game_cut=center-axis*fit_offset,center-axis*game_offset
        source_ids=groups(canonical,side,("LowerArm","Hand",*DIGITS))
        old_ring,removed=cut_fitting(graph,layer,[destinations[i] for i in source_ids],fit_cut,axis)
        old,old_layer,source_ring=game_patch(skin,xyz,weight,source_ids,game_cut,axis,destinations)
        copied={}
        for v in old.verts:
            other=graph.verts.new(v.co)
            reset_weights(other,layer,dict(v[old_layer].items()))
            copied[v]=other
        for face in old.faces:
            graph.faces.new(tuple(copied[v] for v in face.verts))
        hand_ring=[copied[v] for v in source_ring]
        n_vertices,n_faces=len(old.verts),len(old.faces)
        old.free()
        old_ring=align_cycle(old_ring,fit_cut,x,y,0.)
        angle=math.atan2(*lateral(old_ring[0],fit_cut,x,y)[::-1])
        hand_ring=align_cycle(hand_ring,game_cut,x,y,angle)
        hand_ring=best_seam_phase(old_ring,hand_ring,layer)
        x_arc,y_arc=fractions(old_ring),fractions(hand_ring)
        mid=[]
        for i in range(len(hand_ring)):
            s=i/len(hand_ring)
            a,wa=sample(old_ring,x_arc,layer,s)
            b,wb=sample(hand_ring,y_arc,layer,s)
            v=graph.verts.new(a.lerp(b,.5))
            reset_weights(v,layer,lerp_weights(wa,wb,.5))
            mid.append(v)
        bridge(graph,old_ring,mid)
        bridge(graph,mid,hand_ring)
        result[side]={"fit_faces_removed":removed,"game_vertices_preserved":n_vertices,
                      "game_faces_preserved":n_faces,"forearm_rings":[len(old_ring),len(mid),len(hand_ring)]}
    bmesh.ops.recalc_face_normals(graph,faces=list(graph.faces))
    for face in graph.faces:
        face.smooth=True
    graph.to_mesh(obj.data)
    graph.free()
    obj.data.update()
    result["smoothed_finger_vertices"]=soften_finger_weights(obj,canonical)
    relax_fitting_contours(obj,rig,canonical)
    result["topology"]=topology(obj.data)
    return result


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("output",type=Path)
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    if args.output.exists():
        raise ValueError("Use a new output path")
    obj=bpy.data.objects[BODY]
    result=graft(obj,bpy.data.objects["02 | Near game surfaces • Skin"],bpy.data.objects[RIG])
    bpy.data.texts.new("Traveler • Preserved game hand surface").write(json.dumps(result,indent=2))
    print("HAND_SURFACE",json.dumps(result),flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output),compress=True)


if __name__=="__main__":
    main()
