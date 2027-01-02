"""Use adult MPFB section shapes to refit the authoring-only Traveler suit."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np
from scipy.interpolate import PchipInterpolator, RegularGridInterpolator
from scipy.ndimage import gaussian_filter
from scipy.sparse import csr_matrix

sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit_anatomy import smoothstep, unit
from fit_body import BODY, RIG, points, topology, weights
from review_mpfb_reference import read_obj


def load_reference(obj_path,target):
    xyz,groups=read_obj(obj_path)
    with gzip.open(target,"rt") as handle:
        for line in handle:
            if line.strip() and not line.startswith("#"):
                index,*shift=line.split()
                xyz[int(index)]+=np.asarray(shift,dtype=float)
    body=groups["body"]
    visible=np.unique(np.concatenate(body))
    xyz=xyz[:,[0,2,1]]*np.array([1,-1,1])
    xyz*=1.7284628/np.ptp(xyz[visible,2])
    xyz[:,2]-=xyz[visible,2].min()
    landmarks={name.removeprefix("joint-"):xyz[np.unique(np.concatenate(faces))].mean(axis=0)
               for name,faces in groups.items() if name.startswith("joint-")}
    return xyz,body,landmarks


def basis(a,b,direction):
    axis=unit(b-a)
    r=direction-axis*np.dot(direction,axis)
    r=unit(r)
    return axis,r,np.cross(axis,r)


def radial_sections(tree,centers,u,v,angles,radius=.34):
    result=np.full((len(centers),len(angles)),np.nan)
    shifts=np.zeros((len(centers),2))
    dirs=[Vector(np.cos(t)*u+np.sin(t)*v) for t in angles]
    coarse=dirs[::6]
    offsets=[(0.,0.)]+[(r*np.cos(t),r*np.sin(t))
                         for r in (.009,.017,.026,.038) for t in angles[::6]]
    for i,center in enumerate(centers):
        chosen=None
        for x,y in offsets:
            point=Vector(center+x*u+y*v)
            probes=[tree.ray_cast(point,d,radius) for d in coarse]
            inside=sum(hit[3] is not None and hit[1].dot(d)>0 for hit,d in zip(probes,coarse))
            if inside>=len(coarse)-1:
                shifts[i]=x,y
                chosen=point
                break
        if chosen is None:
            continue
        for j,direction in enumerate(dirs):
            _,_,_,distance=tree.ray_cast(chosen,direction,radius)
            result[i,j]=np.nan if distance is None else distance
    complete=[]
    for i,row in enumerate(result):
        valid=np.flatnonzero(np.isfinite(row))
        if len(valid)<len(row)*.75:
            continue
        row[~np.isfinite(row)]=np.interp(np.flatnonzero(~np.isfinite(row)),valid,row[valid],period=len(row))
        complete.append(i)
    if len(complete)<len(centers)*.35:
        raise ValueError(f"Too few closed reference sections ({len(complete)}/{len(centers)})")
    for j in range(result.shape[1]):
        result[:,j]=np.interp(np.arange(len(result)),complete,result[complete,j])
    for j in range(2):
        shifts[:,j]=np.interp(np.arange(len(result)),complete,shifts[complete,j])
    return result,shifts

def lookup(curves,stations,angles,s,q):
    polar=np.column_stack((np.clip(s,stations[0],stations[-1]),np.mod(q,2*np.pi)))
    grid=np.column_stack((curves,curves[:,0]))
    return RegularGridInterpolator((stations,np.append(angles,2*np.pi)),grid)(polar)


def fair_junctions(surface, graph, game, z):
    """Smooth the cylindrical joins while preserving the overall sections."""
    zone=np.zeros(len(surface))
    for side in ("Left","Right"):
        for joint,radius in (("UpperArm",.067),("LowerArm",.045),
                             ("UpperLeg",.086),("Foot",.041)):
            distance=np.linalg.norm(surface-game[side+joint],axis=1)
            zone=np.maximum(zone,1-smoothstep(distance,radius*.3,radius))
    waist=smoothstep(z,.934,.977)*(1-smoothstep(z,1.073,1.169))
    waist*=1-smoothstep(abs(surface[:,0]-game["Hips"][0]),.13,.22)
    zone=np.maximum(zone,.56*waist)
    strength=zone[:,None]
    result=surface.copy()
    for _ in range(54):
        result+=.35*strength*(graph@result-result)
        result-=.16*strength*(graph@result-result)
    return result


def torso_field(xyz,old_tree,adult_tree,ref_joints,game,angles):
    z=xyz[:,2]
    columns=[
        (.915,"pelvis","Hips"),
        (.983,"spine-4","Hips"),
        (1.063,"spine-3","Hips"),
        (1.192,"spine-2","Spine"),
        (1.334,"spine-1","Chest"),
        (1.430,"l-clavicle","UpperChest"),
        (1.493,"neck","Neck"),
        (1.518,"head","Head"),
    ]
    knots=np.array([v[0] for v in columns])
    q=np.linspace(.917,1.515,29)
    reference=np.array([ref_joints[a] for _,a,_ in columns])
    reference[:,0]=0.
    reference[-1,2]=1.50
    target=np.array([game[b] for _,_,b in columns])
    target[:,2]=knots
    target[:,1]+=np.array([.008,.009,.007,.003,.003,.001,0.,0.])
    p0=PchipInterpolator(knots,reference,axis=0)(q)
    p1=PchipInterpolator(knots,target,axis=0)(q)
    e0,e1=np.eye(3)[:2]
    adult,_=radial_sections(adult_tree,p0,e0,e1,angles)
    original,shift=radial_sections(old_tree,p1,e0,e1,angles)
    # Smooth the axial profile before adapting the template's angular sections.
    shape=original.copy()
    for _ in range(7):
        shape[1:-1]=.53*shape[1:-1]+.235*(shape[:-2]+shape[2:])
    scale=np.clip(np.median(shape/adult,axis=1),.64,1.19)
    blend=smoothstep(q,.917,.981)*(1-smoothstep(q,1.452,1.515))
    template=adult*scale[:,None]
    profile=shape+.72*blend[:,None]*(template-shape)
    center=PchipInterpolator(knots,target[:,:2],axis=0)(np.clip(z,*knots[[0,-1]]))
    center+=np.column_stack([np.interp(z,q,shift[:,i]) for i in range(2)])
    radial=xyz[:,:2]-center
    angle=np.arctan2(radial[:,1],radial[:,0])
    length=np.linalg.norm(radial,axis=1)
    # Keep the broad chest/back and waist changes while damping isolated
    # peaks where an angular ray grazes the shoulder or moves past an opening.
    displacement=gaussian_filter(profile-original,(2.1,2.6),mode=("nearest","wrap"))
    change=np.clip(lookup(displacement,q,angles,z,angle),-.021,.010)
    return np.column_stack((radial*(change/np.maximum(length,1e-6))[:,None],np.zeros(len(xyz))))


def limb_field(xyz,old_tree,adult_tree,a,b,ref_a,ref_b,angles,start,end,cap):
    axis,u,v=basis(a,b,np.array([0.,-1.,0.]))
    _,ru,rv=basis(ref_a,ref_b,np.array([0.,-1.,0.]))
    stations=np.linspace(start,end,15)
    old_profile,shift=radial_sections(old_tree,a+stations[:,None]*(b-a),u,v,angles,.145)
    adult_profile,_=radial_sections(adult_tree,ref_a+stations[:,None]*(ref_b-ref_a),ru,rv,angles,.145)
    ratio=np.clip(np.median(old_profile/adult_profile),.73,1.22)
    profile=gaussian_filter(adult_profile*ratio-old_profile,(1.6,2.0),mode=("nearest","wrap"))
    profile=np.clip(profile,-cap,cap*.63)
    t=(xyz-a)@axis/np.linalg.norm(b-a)
    shift_vector=np.interp(t,stations,shift[:,0])[:,None]*u+np.interp(t,stations,shift[:,1])[:,None]*v
    ray=xyz-a-t[:,None]*(b-a)-shift_vector
    q=np.arctan2(ray@v,ray@u)
    taper=smoothstep(t,start,start+.14)*(1-smoothstep(t,end-.14,end))
    change=lookup(profile,stations,angles,t,q)*taper
    return ray*(change/np.maximum(np.linalg.norm(ray,axis=1),1e-7))[:,None]-.33*taper[:,None]*shift_vector


def refit(obj,rig,ref_mesh,body,ref_joints):
    xyz=points(obj)
    names=[b.name for b in rig.data.bones]
    game={b.name:np.array(b.head_local) for b in rig.data.bones}
    w=weights(obj,names)
    index={n:i for i,n in enumerate(names)}
    fit_tree=BVHTree.FromPolygons(xyz.tolist(),[tuple(f.vertices) for f in obj.data.polygons])
    adult_tree=BVHTree.FromPolygons(ref_mesh.tolist(),body)
    angles=np.linspace(0.,2*np.pi,48,endpoint=False)
    offset=np.zeros_like(xyz)
    z=xyz[:,2]
    core=w[:,[index[n] for n in ("Hips","Spine","Chest","UpperChest","Neck","LeftShoulder","RightShoulder")]].sum(axis=1)
    torso_weight=core*smoothstep(z,.912,.973)*(1-smoothstep(z,1.485,1.527))
    torso_weight*=1-smoothstep(abs(xyz[:,0]-game["Hips"][0]),.147,.200)
    offset+=torso_field(xyz,fit_tree,adult_tree,ref_joints,game,angles)*torso_weight[:,None]
    segments=(
        ("UpperArm","LowerArm","shoulder","elbow",.20,.92,.016),
        ("LowerArm","Hand","elbow","hand",.04,.54,.010),
        ("UpperLeg","LowerLeg","upper-leg","knee",.075,.925,.018),
        ("LowerLeg","Foot","knee","ankle",.06,.94,.014),
        ("Foot","Toes","ankle","foot-1",.21,.87,.006),
    )
    for side,tag in (("Left","l-"),("Right","r-")):
        for start,finish,ref_start,ref_finish,lo,hi,cap in segments:
            name=side+start
            group=w[:,index[name]]
            if start=="UpperLeg":
                group=np.minimum(1.,group+.27*core*smoothstep(xyz[:,0]*(1 if side=="Left" else -1),.026,.074))
            a,b=game[name],game[side+finish]
            r0,r1=ref_joints[tag+ref_start],ref_joints[tag+ref_finish]
            if start=="Foot":
                r1=r1+np.array([0.,0.,.021])
            try:
                delta=limb_field(xyz,fit_tree,adult_tree,a,b,r0,r1,angles,lo,hi,cap)
            except ValueError as error:
                raise ValueError(name+": "+str(error)) from error
            offset+=group[:,None]*delta
    ends=np.array([edge.vertices[:] for edge in obj.data.edges])
    u,v=np.concatenate((ends,ends[:,::-1])).T
    graph=csr_matrix((1/np.bincount(u)[u],(u,v)),shape=(len(xyz),len(xyz)))
    active=np.linalg.norm(offset,axis=1)>.00015
    for _ in range(24):
        neighbor=graph@offset
        offset[active]+=.48*(neighbor[active]-offset[active])
    offset=fair_junctions(xyz+offset,graph,game,z)-xyz
    # Preserve the approved face, hands, and the sole/toe reach. The source
    # topology remains closed and keeps the same game bind.
    offset*= (1-smoothstep(z,1.49,1.53))[:,None]
    offset[:,2]*=smoothstep(z,.025,.075)
    lengths=np.linalg.norm(offset,axis=1)
    obj.data.vertices.foreach_set("co",(xyz+offset).astype(np.float32).ravel())
    obj.data.update()
    result=topology(obj.data)
    result["max_change_mm"]=float(1000*lengths.max())
    result["surface_greater_than_5mm"]=int((lengths>.005).sum())
    result["torso_p95_change_mm"]=float(1000*np.quantile(lengths[torso_weight>.4],.95))
    return result


def main():
    p=argparse.ArgumentParser()
    p.add_argument("obj",type=Path)
    p.add_argument("target",type=Path)
    p.add_argument("out",type=Path)
    args=p.parse_args(sys.argv[sys.argv.index("--")+1:])
    if args.out.exists():
        raise ValueError("Write a separate fitting candidate")
    reference,faces,landmarks=load_reference(args.obj,args.target)
    result=refit(bpy.data.objects[BODY],bpy.data.objects[RIG],reference,faces,landmarks)
    result["ref_obj_sha256"]=hashlib.sha256(args.obj.read_bytes()).hexdigest()
    result["ref_target_sha256"]=hashlib.sha256(args.target.read_bytes()).hexdigest()
    bpy.data.texts.new("Traveler • Adult reference sections").write(json.dumps(result,indent=2))
    print("ADULT_FIT",json.dumps(result),flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.out),compress=True)


if __name__=="__main__":
    main()
