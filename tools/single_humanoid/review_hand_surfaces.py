"""Compare preserved hands against the fitting proxy and both production LODs."""
import argparse
from pathlib import Path
import json
import sys

import bpy
import bmesh
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_anatomy import DIGITS, groups
from fit_body import BODY, RIG, points, weights
from review_anatomy import frame, isolate_hand, pose_hands
from review_fit_body import camera_setup, dress_overlap, evaluated, point, set_pose, shoot


def linear_skin(obj, rig, joints, ownership):
    # The imported scene stores the same mesh-space inverse binds.
    xyz = np.column_stack((points(obj),np.ones(len(obj.data.vertices))))
    result = np.zeros((len(xyz),3))
    for j in np.flatnonzero(ownership.max(axis=0)):
        joint = joints[j]
        matrix = np.array(rig.pose.bones[joint].matrix @ rig.data.bones[joint].matrix_local.inverted())
        result += ownership[:,j,None]*(xyz @ matrix.T)[:,:3]
    return result


def cross_sections(obj, xyz, rig, side, ownership, eligible):
    wrist = point(rig.pose.bones[side+"Hand"])
    axis = (wrist-point(rig.pose.bones[side+"LowerArm"])).normalized()
    _,radial,_ = frame(rig,side)
    radial = (radial-axis*radial.dot(axis)).normalized()
    normal = axis.cross(radial)
    radial,normal,axis,wrist = map(np.array,(radial,normal,axis,wrist))
    edges = np.array([e.vertices[:] for e in obj.data.edges])
    edges = edges[(ownership[:,eligible].sum(axis=1)[edges]>.45).all(axis=1)]
    position = (xyz-wrist) @ axis
    result = {}
    for offset in (-.090,-.065,-.040,-.020,0.):
        a,b = position[edges].T
        hits = ((a<offset)&(b>=offset))|((b<offset)&(a>=offset))
        pair = edges[hits]
        t=(offset-a[hits])/(b[hits]-a[hits])
        sample = xyz[pair[:,0]]+t[:,None]*(xyz[pair[:,1]]-xyz[pair[:,0]])
        span=np.ptp(np.column_stack((sample@radial,sample@normal)),axis=0)
        result[str(round(1000*offset))]=np.round(1000*span,3).tolist()
    return result


def main():
    p=argparse.ArgumentParser()
    p.add_argument("previous",type=Path)
    p.add_argument("out",type=Path)
    p.add_argument("--skip-images",action="store_true")
    args=p.parse_args(sys.argv[sys.argv.index("--")+1:])
    args.out.mkdir(exist_ok=True,parents=True)
    rig=bpy.data.objects[RIG]
    fit=bpy.data.objects[BODY]
    with bpy.data.libraries.load(str(args.previous),link=False) as (src,dst):
        dst.objects=[BODY]
    prior,=dst.objects
    fit.users_collection[0].objects.link(prior)
    prior.modifiers[0].object=rig
    objects={"prior":prior,"graft":fit,"near":bpy.data.objects["02 | Near game surfaces • Skin"],
             "far":bpy.data.objects["03 | Far game surfaces • Skin"]}
    for collection in bpy.context.scene.collection.children:
        collection.hide_viewport=False
        collection.hide_render=True
    for obj in objects.values():
        obj.hide_set(False)
    names=[bone.name for bone in rig.data.bones]
    assert len(names)==91
    camera=None
    if not args.skip_images:
        camera=camera_setup()
        scene=bpy.context.scene
        scene.render.resolution_x=790
        scene.render.resolution_y=790
        scene.render.image_settings.file_format="JPEG"
        scene.render.image_settings.quality=94
    results={}
    for label,obj in objects.items():
        ownership=weights(obj,names)
        before=points(obj)
        edges=np.array([e.vertices[:] for e in obj.data.edges])
        rest=np.linalg.norm(before[edges[:,0]]-before[edges[:,1]],axis=1)
        arm=next(m for m in obj.modifiers if m.type=="ARMATURE")
        original_mode=arm.use_deform_preserve_volume
        arm.use_deform_preserve_volume=False
        result={"original_preserve_volume": original_mode,"poses":{}}
        results[label]=result
        for pose in ("bind","open","relaxed","grip"):
            set_pose(rig,"bind")
            if pose!="bind":
                pose_hands(rig,pose)
            local=evaluated(obj)
            predicted=linear_skin(obj,rig,names,ownership)
            arm.use_deform_preserve_volume=True
            bpy.context.view_layer.update()
            dual=evaluated(obj)
            arm.use_deform_preserve_volume=False
            bpy.context.view_layer.update()
            record={}
            result["poses"][pose]=record
            for side in ("Left","Right"):
                eligible=groups(names,side,("LowerArm","Hand",*DIGITS))
                fingers=groups(names,side,DIGITS)
                hand=ownership[:,eligible].sum(axis=1)>.6
                digit=ownership[:,fingers].sum(axis=1)>.4
                sample=digit[edges].all(axis=1)&(rest>.0005)
                extension=np.linalg.norm(local[edges[:,0]]-local[edges[:,1]],axis=1)-rest
                record[side]={
                    "finger_edges":int(sample.sum()),
                    "extension_p95_mm":float(1000*np.quantile(extension[sample],.95)),
                    "extension_max_mm":float(1000*extension[sample].max()),
                    "linear_reference_error_max_mm":float(1000*np.linalg.norm(local[hand]-predicted[hand],axis=1).max()),
                    "dual_vs_linear_p95_mm":float(1000*np.quantile(np.linalg.norm(local[hand]-dual[hand],axis=1),.95)),
                }
                if pose in ("bind","grip"):
                    record[side]["sections_width_depth_mm"]=cross_sections(obj,local,rig,side,ownership,eligible)
            if camera and pose in ("bind","open","relaxed","grip"):
                side="Left"
                line,radial,palm=frame(rig,side)
                center=point(rig.pose.bones[side+"Hand"])+line*.052
                crop=isolate_hand(obj,rig,side,names,margin=-.145)
                wrist=point(rig.pose.bones[side+"Hand"])
                elbow=point(rig.pose.bones[side+"LowerArm"])
                cut_axis=(wrist-elbow).normalized()
                b=bmesh.new()
                b.from_mesh(crop.data)
                bmesh.ops.bisect_plane(b,geom=list(b.verts)+list(b.edges)+list(b.faces),
                                       dist=1e-6,plane_co=wrist-cut_axis*.070,
                                       plane_no=cut_axis,clear_inner=True)
                b.to_mesh(crop.data)
                b.free()
                crop.data.materials.clear()
                crop.data.materials.append(fit.data.materials[0])
                camera_views={"palm":palm,"back":-palm,"side":radial}
                if pose!="grip":
                    camera_views.pop("back")
                for angle,direction in camera_views.items():
                    shoot(args.out,camera,f"{label}-{pose}-{angle}",direction*3,center,.276)
                mesh=crop.data
                bpy.data.objects.remove(crop,do_unlink=True)
                bpy.data.meshes.remove(mesh)
        arm.use_deform_preserve_volume=original_mode
        if label in ("prior","graft"):
            result["clothes"]={}
            for pose in ("bind","crouch","walk"):
                set_pose(rig,pose)
                if pose=="crouch":
                    pose_hands(rig,pose)
                posed=evaluated(obj)
                result["clothes"][pose]={lod:dress_overlap(obj,posed,lod) for lod in ("near","far")}
    (args.out/"hand-review.json").write_text(json.dumps(results,indent=2)+"\n")
    print("HAND_SURFACE_REVIEW",json.dumps(results),flush=True)


if __name__=="__main__":
    main()
