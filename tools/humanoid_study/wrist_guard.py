"""Create a separate wrist-calibrated copy of one #35 Blender Action."""

import argparse
import json
import math
from pathlib import Path
import re
import sys

import bpy
from mathutils import Quaternion, Vector

MOTION_TOOLS = Path(__file__).resolve().parents[1]/"motion"
sys.path.insert(0,str(MOTION_TOOLS))
from retarget import PROJECT, digest, export_glb  # noqa: E402


def decompose(rotation, axis):
    q = rotation.normalized()
    if q.w < 0:
        q.negate()
    projected = axis*Vector(q[1:]).dot(axis)
    twist = Quaternion((q.w,*projected))
    if twist.magnitude < 1e-7:
        twist = Quaternion()
    else:
        twist.normalize()
    swing = (q @ twist.inverted()).normalized()
    signed_twist = 2*math.atan2(Vector(twist[1:]).dot(axis),twist.w)
    return swing, signed_twist


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--metadata",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--name",required=True)
    parser.add_argument("--twist",type=float,default=20.,help="Maximum local twist in degrees.")
    parser.add_argument("--swing",type=float,default=25.,help="Maximum hand-to-forearm bend in degrees.")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    if bpy.app.version!=(4,3,2) or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]{0,63}",args.name):
        raise ValueError("Use Blender 4.3.2 and a valid ASCII clip name.")
    if not 0<=args.twist<=90 or not 0<=args.swing<=90:
        raise ValueError("Limits must be 0..90 degrees.")
    manifest = json.loads(args.metadata.read_text())
    source_blend = Path(bpy.data.filepath).resolve(strict=True)
    if source_blend != args.metadata.with_suffix(".blend").resolve():
        raise ValueError("Open the original #35 output Blender file that accompanies --metadata.")
    if manifest["schema"]!="islandlife.humanoid/1" or manifest["target_sha256"]!=digest(PROJECT/"avatar/TravelFar.glb"):
        raise ValueError("Expected a #35 Traveler motion sidecar.")
    rig, = [o for o in bpy.data.objects if o.type=="ARMATURE"]
    action = rig.animation_data.action
    if len(rig.data.bones)!=80 or action.name!=manifest["name"]:
        raise ValueError("Expected one original baked Traveler Action.")
    scene = bpy.context.scene
    frames = manifest["frames"]
    limits = (math.radians(args.twist),math.radians(args.swing))
    report = {}
    for side in ("L","R"):
        hand = rig.pose.bones["Hand"+side]
        base = rig.data.bones["Middle.01."+side].head_local
        inverse_rest = hand.bone.matrix_local.to_quaternion().inverted()
        axis = inverse_rest @ (base-hand.bone.head_local).normalized()
        forearm = inverse_rest @ (hand.bone.head_local-hand.parent.bone.head_local).normalized()
        # Treat collinearity with the actual posed forearm as neutral. The
        # target bind has a wrist angle of its own, so limiting rotation from
        # the bind alone can leave the wrist bent at the limit.
        neutral = axis.rotation_difference(forearm)
        path = hand.path_from_id("rotation_quaternion")
        channels = [action.fcurves.find(path,index=i) for i in range(4)]
        if any(channel is None or len(channel.keyframe_points)!=frames for channel in channels):
            raise ValueError("Expected a complete baked wrist quaternion at every frame.")
        before = [0.,0.]
        after = [0.,0.]
        previous = None
        for n in range(frames):
            points = [channel.keyframe_points[n] for channel in channels]
            if any(abs(point.co.x-n)>.0001 for point in points):
                raise ValueError("This tool expects dense frame-zero-based wrist keys.")
            swing, twist = decompose(neutral.inverted() @ Quaternion([point.co.y for point in points]),axis)
            before[0] = max(before[0], abs(twist))
            before[1] = max(before[1],swing.angle)
            clamped_twist = max(-limits[0],min(limits[0],twist))
            amount = min(1.,limits[1]/max(swing.angle,1e-7))
            result = (neutral @ Quaternion().slerp(swing,amount) @ Quaternion(axis,clamped_twist)).normalized()
            if previous is not None and previous.dot(result)<0:
                result.negate()
            previous = result
            for point,value in zip(points,result):
                point.co.y = value
                point.interpolation = "LINEAR"
            after[0] = max(after[0],abs(clamped_twist))
            after[1] = max(after[1],(result @ axis).angle(forearm))
        for channel in channels:
            channel.update()
        report[hand.name] = {"peak_before_deg":[math.degrees(v) for v in before],
                             "peak_after_deg":[math.degrees(v) for v in after]}
    out = args.out.resolve()
    if out.is_relative_to(PROJECT) and not out.is_relative_to(PROJECT/"build"):
        raise ValueError("Use an external directory or ignored build/ subdirectory.")
    out.mkdir(parents=True,exist_ok=False)
    if out.is_relative_to(PROJECT/"build"):
        (PROJECT/"build/.gdignore").touch()
    action.name = args.name
    scene.frame_set(0)
    output = out/(args.name+".glb")
    export_glb(output,rig,set(manifest["exported_bones"]))
    bpy.ops.wm.save_as_mainfile(filepath=str(out/(args.name+".blend")),compress=True)
    manifest.update(name=args.name,glb_sha256=digest(output),wrist_study=report,
                    input_action_sha256=digest(source_blend))
    # Wrist edits change the full-body rotation seam; omit the old value.
    manifest.pop("local_rotation_seam_rad",None)
    (out/(args.name+".json")).write_text(json.dumps(manifest,indent=2,allow_nan=False)+"\n")
    print("WRIST [twist, swing] degrees",report)


if __name__=="__main__":
    main()
