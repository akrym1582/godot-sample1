"""Render the adult fitting shell and sleeve/garment checks in matched poses."""
import argparse
import json
from pathlib import Path
import sys

import bpy
import numpy as np
from scipy.interpolate import RBFInterpolator

sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit_body import BODY, COLLECTION, RIG, points, weights
from refit_adult_body import load_reference
from review_anatomy import pose_hands
from review_fit_body import camera_setup, dress_overlap, evaluated, set_pose, shoot


def reference_suit(rig, source, target):
    # Display the actual CC0 tights helper, without the unclothed body or
    # genital/face helpers. Register the reference posture only for comparison.
    xyz,_,ref=load_reference(source,target)
    from review_mpfb_reference import read_obj
    _,groups=read_obj(source)
    pairs={
        "pelvis":"Hips","spine-2":"Spine","spine-1":"Chest","neck":"Neck",
        "head":"Head",
    }
    for tag,side in (("l-","Left"),("r-","Right")):
        for k,v in (("clavicle","Shoulder"),("shoulder","UpperArm"),("elbow","LowerArm"),
                    ("hand","Hand"),("upper-leg","UpperLeg"),("knee","LowerLeg"),
                    ("ankle","Foot"),("foot-1","Toes"),("finger-3-1","MiddleProximal")):
            pairs[tag+k]=side+v
    known=np.array([ref[k] for k in pairs])
    game=np.array([rig.data.bones[v].head_local for v in pairs.values()])
    deform=RBFInterpolator(known,game-known,smoothing=.0008,kernel="thin_plate_spline")
    faces=groups["helper-tights"]
    used=np.unique(np.concatenate(faces))
    inverse={int(i):j for j,i in enumerate(used)}
    mesh=bpy.data.meshes.new("MPFB reference tights")
    mesh.from_pydata((xyz[used]+deform(xyz[used])).tolist(),[],
                     [[inverse[i] for i in face] for face in faces])
    mesh.polygons.foreach_set("use_smooth",np.ones(len(mesh.polygons),dtype=bool))
    matte=bpy.data.materials.new("Reference • opaque technical suit")
    matte.diffuse_color=(.30,.25,.17,1.)
    mesh.materials.append(matte)
    result=bpy.data.objects.new("CC0 adult tights • registered guide",mesh)
    bpy.context.scene.collection.objects.link(result)
    return result


def compare(previous,body,rig):
    names=[joint.name for joint in rig.data.bones]
    sets=["Hand","Thumb","Index","Middle","Ring","Little"]
    ids=[i for i,n in enumerate(names) if any(part in n for part in sets)]
    base,shaped=points(previous),points(body)
    w0,w1=weights(previous,names),weights(body,names)
    assert np.array_equal(w0,w1)
    assert len(names)==91 and base.shape==shaped.shape
    delta=np.linalg.norm(shaped-base,axis=1)
    result={"max_head_shift_mm":float(1000*delta[base[:,2]>1.53].max()),
            "max_hand_shift_mm":float(1000*delta[w0[:,ids].sum(1)>.75].max()),
            "changed_more_than_5mm":int((delta>.005).sum()),"forms":{}}
    assert result["max_head_shift_mm"]<.01 and result["max_hand_shift_mm"]<.01
    for label,obj in (("previous",previous),("adult",body)):
        edges=np.array([e.vertices[:] for e in obj.data.edges])
        xyz=points(obj)
        length=np.linalg.norm(xyz[edges[:,0]]-xyz[edges[:,1]],axis=1)
        long=length>.0005
        forms={}
        for pose in ("bind","walk","raised","crouch"):
            set_pose(rig,pose)
            if pose in ("crouch","raised"):
                pose_hands(rig,pose)
            live=evaluated(obj)
            assert np.isfinite(live).all()
            extension=np.linalg.norm(live[edges[:,0]]-live[edges[:,1]],axis=1)-length
            forms[pose]={"edge_extension_p95_mm":float(1000*np.quantile(extension[long],.95)),
                         "cloth_faces":{lod:dress_overlap(obj,live,lod) for lod in ("near","far")}}
        result["forms"][label]=forms
    return result

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("previous",type=Path)
    parser.add_argument("obj",type=Path)
    parser.add_argument("target",type=Path)
    parser.add_argument("out",type=Path)
    parser.add_argument("--measure-only",action="store_true")
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    args.out.mkdir(exist_ok=True,parents=True)
    body=bpy.data.objects[BODY]
    rig=bpy.data.objects[RIG]
    with bpy.data.libraries.load(str(args.previous),link=False) as (src,dst):
        dst.objects=[BODY]
    previous,=dst.objects
    previous.modifiers[0].object=rig
    form=bpy.data.collections[COLLECTION]
    form.objects.link(previous)
    for c in bpy.context.scene.collection.children:
        c.hide_viewport=False
        c.hide_render=c!=form
    report=compare(previous,body,rig)
    (args.out/"adult-fit-review.json").write_text(json.dumps(report,indent=2)+"\n")
    print("ADULT_FORM_REVIEW",json.dumps(report),flush=True)
    if args.measure_only:
        return
    camera=camera_setup()
    scene=bpy.context.scene
    scene.render.resolution_x=640
    scene.render.resolution_y=820
    scene.render.image_settings.file_format="JPEG"
    scene.render.image_settings.quality=94
    ref=reference_suit(rig,args.obj,args.target)
    cameras={"front":(0,-3,0),"side":(3,0,0),"rear":(0,3,0)}
    for label,obj in (("previous",previous),("adult",body),("reference",ref)):
        previous.hide_render=obj!=previous
        body.hide_render=obj!=body
        ref.hide_render=obj!=ref
        set_pose(rig,"bind")
        for view,offset in cameras.items():
            shoot(args.out,camera,label+"-"+view,offset,(0,-.015,.88),1.96)
        if obj==ref:
            continue
        set_pose(rig,"crouch")
        pose_hands(rig,"crouch")
        shoot(args.out,camera,label+"-crouch",(3,0,0),(0,-.03,.79),1.90)
        set_pose(rig,"raised")
        pose_hands(rig,"raised")
        shoot(args.out,camera,label+"-raised",(0,-3,0),(0,0,.92),2.09)
        set_pose(rig,"bind")
        shoot(args.out,camera,label+"-collar",(2,-3,.12),(0,-.018,1.38),.59)
        shoot(args.out,camera,label+"-shoe",(2,-3,.35),(0,-.035,.13),.59)
        for lod,collection in [("near","02 | Near game surfaces"),("far","03 | Far game surfaces")]:
            c=bpy.data.collections[collection]
            c.hide_render=False
            for part in c.objects:
                part.hide_render=not part.name.endswith("Silk")
            shoot(args.out,camera,label+"-fit-"+lod,(1.4,-3,.16),(0,-.014,1.13),1.12)
            c.hide_render=True


if __name__=="__main__":
    main()
