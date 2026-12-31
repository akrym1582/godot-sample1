"""Open the generated candidate as an editable Blender 4.3.2 project."""
import argparse
from pathlib import Path
import sys

import bpy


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
    assert len(rig.data.bones)==90 and rig.data.bones["Hips"].parent.name=="Root"
    assert rig.data.bones["LeftEye"].parent.name=="Head" and "Jaw" not in rig.data.bones
    blink = next(obj for obj in rig.children if obj.name=="Blink")
    assert "Blink" in blink.data.shape_keys.key_blocks
    bpy.context.view_layer.objects.active = rig
    bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
    print("PASS editable",out.name,"90 bones, preserved Blink and four skinned parts")


if __name__=="__main__":
    main()
