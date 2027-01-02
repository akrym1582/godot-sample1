"""Inspect a local CC0 MPFB hand and adult proportion reference without its add-on."""
import argparse
import gzip
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector
import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit_anatomy import hand_frame, unit
from fit_body import RIG
from review_fit_body import camera_setup, shoot


def read_obj(path):
    vertices=[]
    groups={}
    group=None
    for line in path.read_text().splitlines():
        fields=line.split()
        if not fields:
            continue
        if fields[0]=="v":
            vertices.append([float(i) for i in fields[1:4]])
        elif fields[0]=="g":
            group=fields[1]
        elif fields[0]=="f":
            groups.setdefault(group,[]).append([int(i.split("/")[0])-1 for i in fields[1:]])
    return np.array(vertices),groups


def main():
    p=argparse.ArgumentParser()
    p.add_argument("obj",type=Path)
    p.add_argument("target",type=Path)
    p.add_argument("out",type=Path)
    args=p.parse_args(sys.argv[sys.argv.index("--")+1:])
    args.out.mkdir(parents=True,exist_ok=True)
    xyz,groups=read_obj(args.obj)
    with gzip.open(args.target,"rt") as handle:
        for line in handle:
            if line.strip() and not line.startswith("#"):
                i,*delta=line.split()
                xyz[int(i)]+=np.array(delta,dtype=float)
    # MakeHuman Y-up to Blender Z-up, then match total skin stature. Joint
    # helper mesh centers are landmarks only and never part of the crop.
    xyz=xyz[:,[0,2,1]]*np.array([1,-1,1])
    body_faces=groups["body"]
    body_idx=np.unique(np.concatenate(body_faces))
    skin=xyz[body_idx]
    rig=bpy.data.objects[RIG]
    height=1.7284628
    xyz*=height/np.ptp(skin[:,2])
    xyz[:,2]-=xyz[body_idx,2].min()
    def landmark(name):
        return xyz[np.unique(np.concatenate(groups["joint-"+name]))].mean(axis=0)
    wrist=landmark("l-hand")
    line=unit(landmark("l-finger-3-1")-wrist)
    radial=landmark("l-finger-2-1")-landmark("l-finger-5-1")
    radial=unit(radial-line*radial.dot(line))
    palm=np.cross(line,radial)
    joints={b.name:np.array(b.head_local) for b in rig.data.bones}
    target,along,across,normal=hand_frame(joints,"Left")
    local=(xyz-wrist) @ np.column_stack((line,radial,palm))
    hand_faces=[f for f in body_faces if np.all(local[f,0]>-.088)
                and np.all(np.linalg.norm(xyz[f]-wrist,axis=1)<.225)]
    world=target+local @ np.column_stack((along,across,normal)).T
    mesh=bpy.data.meshes.new("MPFB • isolated CC0 adult hand")
    mesh.from_pydata(world.tolist(),[],hand_faces)
    mesh.polygons.foreach_set("use_smooth",np.ones(len(mesh.polygons),dtype=bool))
    obj=bpy.data.objects.new("MPFB comparison • hand only",mesh)
    for collection in bpy.context.scene.collection.children:
        collection.hide_render=True
    bpy.context.scene.collection.objects.link(obj)
    material=bpy.data.materials.new("MPFB reference matte")
    material.diffuse_color=(.34,.29,.20,1)
    mesh.materials.append(material)
    camera=camera_setup()
    scene=bpy.context.scene
    scene.render.resolution_x=790
    scene.render.resolution_y=790
    scene.render.image_settings.file_format="JPEG"
    scene.render.image_settings.quality=94
    middle=Vector(target+along*.052)
    shoot(args.out,camera,"reference-palm",Vector(normal)*3,middle,.276)
    shoot(args.out,camera,"reference-side",Vector(across)*3,middle,.276)
    wire=obj.modifiers.new("Joint loop reference","WIREFRAME")
    wire.thickness=.0007
    shoot(args.out,camera,"reference-topology",Vector(-normal)*3,middle,.276)
    index=np.unique(np.concatenate(hand_faces))
    torso={}
    for z in (1.035,1.145,1.275,1.365):
        ring=xyz[body_idx]
        ring=ring[(abs(ring[:,2]-z)<.015)&(abs(ring[:,0])<.182)]
        torso[str(z)]=np.round(1000*np.ptp(ring[:,:2],axis=0),2).tolist()
    result={
        "normalized_height_m":height,
        "shoulder_joint_spacing_mm":float(1000*np.linalg.norm(landmark("l-shoulder")-landmark("r-shoulder"))),
        "hand_longitudinal_mm":float(1000*local[index,0].max()),
        "hand_palm_width_mm":float(1000*np.ptp(local[index][(local[index,0]>.046)&(local[index,0]<.076),1])),
        "hand_faces":len(hand_faces),
        "hand_quads":sum(len(face)==4 for face in hand_faces),
        "torso_screen_width_depth_mm":torso,
    }
    (args.out/"mpfb-reference.json").write_text(json.dumps(result,indent=2)+"\n")
    print("MPFB_REFERENCE",result,flush=True)


if __name__=="__main__":
    main()
