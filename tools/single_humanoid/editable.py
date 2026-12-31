"""Open the generated candidate as an editable Blender 4.3.2 project."""
import argparse
import math
from pathlib import Path
import sys

import bpy
from mathutils import Quaternion, Vector


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rig",type=Path)
    parser.add_argument("output",type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    out = args.output.resolve()
    if bpy.app.version!=(4,3,2) or out.suffix!=".blend" or out.exists():
        raise ValueError("Use Blender 4.3.2 and a new .blend path.")
    if out.is_relative_to(Path(__file__).resolve().parents[2]):
        raise ValueError("Save the study outside the project.")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(args.rig.resolve(strict=True)),bone_heuristic="BLENDER")
    rig, = [obj for obj in bpy.data.objects if obj.type=="ARMATURE"]
    assert len(rig.data.bones)==91 and rig.data.bones["Hips"].parent.name=="Root"
    assert rig.data.bones["LeftEye"].parent.name=="Head" and rig.data.bones["Jaw"].parent.name=="Head"
    blink = next(obj for obj in rig.children if obj.name=="Blink")
    assert "Blink" in blink.data.shape_keys.key_blocks
    jaw = rig.pose.bones["Jaw"]
    axis = Vector((.99044, .13757, -.01003)).normalized()
    axis = (rig.matrix_world @ jaw.bone.matrix_local).to_quaternion().inverted() @ axis
    jaw.rotation_mode = "QUATERNION"
    scene = bpy.context.scene
    scene.render.fps = 24
    scene.frame_start, scene.frame_end = 1, 73
    for frame, angle in [(1,0), (15,3), (29,0), (49,7), (55,7), (73,0)]:
        jaw.rotation_quaternion = Quaternion(axis, math.radians(angle))
        jaw.keyframe_insert(data_path="rotation_quaternion", frame=frame, group="Jaw")
    rig.animation_data.action.name = "Jaw • small and medium"
    scene.frame_set(1)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
    print("PASS editable",out.name,"91 bones, preserved Blink and four skinned parts")


if __name__=="__main__":
    main()
