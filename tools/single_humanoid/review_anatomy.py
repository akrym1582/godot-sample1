"""Matched fitting-shell review with anatomically oriented hand poses."""
import argparse
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_anatomy import DIGITS, hand_frame
from fit_body import BODY, COLLECTION, RIG, points, topology, weights
from review_fit_body import aim_joint, camera_setup, dress_overlap, evaluated, point, set_pose, shoot


def frame(rig, side):
    hand = rig.pose.bones[side+"Hand"]
    rest = {bone.name: np.array(bone.head_local) for bone in rig.data.bones}
    _, line, radial, palmar = hand_frame(rest, side)
    move = hand.matrix.to_3x3() @ hand.bone.matrix_local.to_3x3().inverted()
    return tuple((move @ Vector(axis)).normalized() for axis in (line, radial, palmar))


def rotate(rig, name, axis, angle):
    bone = rig.pose.bones[name]
    pivot = point(bone)
    turn = Quaternion(axis.normalized(), np.deg2rad(angle)).to_matrix().to_4x4()
    bone.matrix = Matrix.Translation(pivot) @ turn @ Matrix.Translation(-pivot) @ bone.matrix
    bpy.context.view_layer.update()


def pose_hands(rig, pose):
    for side in ("Left", "Right"):
        if pose in ("open","relaxed","grip"):
            sign = 1 if side == "Left" else -1
            aim_joint(rig, side+"UpperArm", side+"LowerArm", (.61*sign,-.10,-.79))
        if pose in ("crouch", "raised", "open", "relaxed", "grip"):
            elbow, hand = [point(rig.pose.bones[side + joint]) for joint in ("LowerArm","Hand")]
            forearm = (hand-elbow).normalized()
            sign = 1 if side == "Left" else -1
            rotate(rig, side+"LowerArm", forearm, sign*(-20 if pose=="crouch" else 12 if pose=="raised" else 5))
            line, _, palm = frame(rig,side)
            aim = (forearm - .08 * palm).normalized()
            swing = line.rotation_difference(aim)
            if abs(swing.angle) > .0001:
                rotate(rig, side+"Hand", swing.axis, np.rad2deg(swing.angle))
        flex = {"open": (-7,-9,-6), "grip": (49,65,27),
                "relaxed": (12,19,10)}.get(pose,(10,16,8))
        line, radial, palm = frame(rig, side)
        for digit in DIGITS[1:]:
            for joint, amount in zip(("Proximal","Intermediate","Distal"), flex):
                # The small fingers naturally close slightly farther.
                scale = {"Index": .84, "Middle": .94, "Ring": 1, "Little": 1.07}[digit]
                rotate(rig, side+digit+joint, line.cross(palm), scale*amount)
        if pose == "grip":
            wrist = point(rig.pose.bones[side+"Hand"])
            for segment, child, along, across, depth in (
                ("Metacarpal", "Proximal", .061, .026, .031),
                ("Proximal", "Distal", .078, .014, .046),
            ):
                pivot = point(rig.pose.bones[side+"Thumb"+segment])
                target = wrist + line*along + radial*across + palm*depth
                aim_joint(rig,side+"Thumb"+segment,side+"Thumb"+child,target-pivot)
            rotate(rig,side+"ThumbDistal",line.cross(palm),20)
            continue
        rotate(rig, side+"ThumbMetacarpal", line.cross(radial),
               {"open":8,"relaxed":-8}.get(pose,-6))
        rotate(rig, side+"ThumbMetacarpal", line.cross(palm),
               {"open":-4,"relaxed":10}.get(pose,9))
        for part, angle in zip(("Proximal","Distal"), (7,6)):
            rotate(rig, side+"Thumb"+part, line.cross(palm), angle)


def measure(obj, rig, base, names):
    current = evaluated(obj)
    assert np.isfinite(current).all()
    skin = weights(obj, names)
    result = {}
    edge = np.array([e.vertices[:] for e in obj.data.edges])
    rest = np.linalg.norm(base[edge[:,0]]-base[edge[:,1]],axis=1)
    posed = np.linalg.norm(current[edge[:,0]]-current[edge[:,1]],axis=1)
    for side in ("Left", "Right"):
        e,h,k = [point(rig.pose.bones[side+j]) for j in ("LowerArm","Hand","MiddleProximal")]
        angle = np.rad2deg((h-e).angle(k-h))
        digit_indices = [i for i,name in enumerate(names)
                         if name.startswith(side) and name.removeprefix(side).startswith(DIGITS)]
        hand_nodes = skin[:, digit_indices].sum(axis=1) > .35
        use = hand_nodes[edge].all(axis=1)
        assert use.sum() > 100
        result[side] = {
            "forearm_palm_angle_deg": float(angle),
            "digit_edge_stretch_p95": float(np.quantile(posed[use]/rest[use],.95)),
            "digit_edge_extension_max_mm": float(1000*(posed[use]-rest[use]).max()),
            "distal_motion_mm": float(1000*np.quantile(np.linalg.norm(current[hand_nodes]-base[hand_nodes],axis=1),.95)),
        }
    return result


def isolate_hand(body, rig, side, names, margin=-.088):
    """Crop at the forearm in model space to keep the torso out of palm views."""
    joints = [i for i, name in enumerate(names) if name.startswith(side)
              and name.removeprefix(side).startswith(("LowerArm","Hand",*DIGITS))]
    skin = weights(body,names)
    vertices = evaluated(body)
    wrist = point(rig.pose.bones[side+"Hand"])
    along = (wrist-point(rig.pose.bones[side+"LowerArm"])).normalized()
    mask = (skin[:,joints].sum(axis=1)>.5) & ((vertices-np.array(wrist)) @ np.array(along) > margin)
    mesh = bpy.data.meshes.new("Isolated hand review crop")
    faces = [tuple(face.vertices) for face in body.data.polygons if mask[list(face.vertices)].all()]
    mesh.from_pydata(vertices.tolist(),[],faces)
    mesh.materials.append(body.data.materials[0])
    mesh.polygons.foreach_set("use_smooth",np.ones(len(mesh.polygons),dtype=bool))
    obj = bpy.data.objects.new("Isolated hand review crop",mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("previous", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--skip-views", action="store_true")
    parser.add_argument("--hands-only",action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    args.output.mkdir(exist_ok=True,parents=True)
    rig = bpy.data.objects[RIG]
    candidate = bpy.data.objects[BODY]
    with bpy.data.libraries.load(str(args.previous),link=False) as (src,dst):
        dst.objects = [BODY]
    previous, = dst.objects
    previous.name = "Traveler • Comparison fitting body"
    candidate.users_collection[0].objects.link(previous)
    previous.modifiers[0].object = rig
    for c in bpy.context.scene.collection.children:
        c.hide_viewport = c.name.startswith(("04 |","05 |","06 |"))
    names = [b.name for b in rig.data.bones]
    result = {"bone_count":len(names),"body":{}}
    assert len(names)==91
    camera = None if args.skip_views else camera_setup()
    for label, body in (("before",previous),("after",candidate)):
        data = {"poses":{},"topology":topology(body.data)}
        result["body"][label] = data
        set_pose(rig,"bind")
        base = evaluated(body)
        skin = weights(body,names)
        assert np.allclose(skin.sum(axis=1),1,atol=1e-6)
        for side in ("Left","Right"):
            for i, n in enumerate(names):
                if n.startswith(side) and n.removeprefix(side).startswith(DIGITS):
                    assert skin[:,i].max() > .08, n
        data["overlap_bind"] = {lod:dress_overlap(body,base,lod) for lod in ("near","far")}
        for z in (1.035,1.145,1.275,1.365):
            ring = base[(abs(base[:,2]-z)<.008)&(skin[:,[names.index(n) for n in
                         ("Hips","Spine","Chest","UpperChest")]].sum(axis=1)>.7)]
            data.setdefault("torso_sections",{})[str(z)] = np.round(1000*np.ptp(ring[:,:2],axis=0),2).tolist()
        for c in bpy.context.scene.collection.children:
            c.hide_render = c.name != COLLECTION
        previous.hide_render = body != previous
        candidate.hide_render = body != candidate
        for pose in ("bind","open","relaxed","grip","crouch","raised","walk"):
            set_pose(rig,pose if pose in ("crouch","raised","walk") else "bind")
            if pose in ("crouch","raised","open","relaxed","grip"):
                if label=="before" and pose=="crouch":
                    data["poses"]["original_crouch"] = measure(body,rig,base,names)
                    if camera and not args.hands_only:
                        shoot(args.output,camera,"before-original-crouch",(3,0,0),(0,-.02,.83),2.12)
                pose_hands(rig,pose)
            data["poses"][pose] = measure(body,rig,base,names)
            if pose in ("crouch","walk"):
                shape = evaluated(body)
                data.setdefault("pose_overlap",{})[pose] = {lod:dress_overlap(body,shape,lod)
                                                             for lod in ("near","far")}
            if not camera:
                continue
            if pose in ("bind","crouch","raised") and not args.hands_only:
                views = {"front":(0,-3,0),"side":(3,0,0),"back":(0,3,0)}
                for angle, direction in views.items():
                    if pose != "bind" and angle == "back":
                        continue
                    shoot(args.output,camera,f"{label}-{pose}-{angle}",direction,
                          (0,-.02,.89 if pose=="bind" else .83),1.94 if pose=="bind" else 2.12)
            if pose in ("open","relaxed","grip","crouch"):
                side = "Left"
                line, radial, palm = frame(rig,side)
                wrist = point(rig.pose.bones[side+"Hand"])
                center = wrist + line*.045
                angles = {"palm":palm+line*.09, "back":-palm+line*.09, "side":radial+line*.08}
                crop = isolate_hand(body,rig,side,names)
                body.hide_render = True
                for name, direction in angles.items():
                    shoot(args.output,camera,f"{label}-{pose}-hand-{name}",direction*3,center,.235)
                mesh = crop.data
                bpy.data.objects.remove(crop,do_unlink=True)
                bpy.data.meshes.remove(mesh)
                body.hide_render = False
            if pose=="bind" and not args.hands_only:
                shoot(args.output,camera,label+"-foot",(2,-2,.45),(0,-.04,.119),.62)
    (args.output/"review.json").write_text(json.dumps(result,indent=2)+"\n")
    print("ANATOMY_REVIEW",json.dumps(result),flush=True)


if __name__=="__main__":
    main()
