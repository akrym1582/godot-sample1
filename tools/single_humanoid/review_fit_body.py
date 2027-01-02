"""Review the authoring-only Traveler fitting body in bind and bent poses."""
import argparse
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_body import BODY, COLLECTION, RIG, SOURCE, points, topology, weights


def point(bone):
    return bone.matrix.translation.copy()


def aim_joint(rig, name, child_name, direction):
    bone, child = (rig.pose.bones[key] for key in [name, child_name])
    head = point(bone)
    axis = (point(child) - head).normalized()
    aim = axis.rotation_difference(Vector(direction).normalized())
    bone.matrix = Matrix.Translation(head) @ aim.to_matrix().to_4x4() @ Matrix.Translation(-head) @ bone.matrix
    bpy.context.view_layer.update()


def set_pose(rig, pose):
    if rig.animation_data:
        rig.animation_data.action = bpy.data.actions.get("Walk") if pose == "walk" else None
    for bone in rig.pose.bones:
        bone.matrix_basis.identity()
    bpy.context.scene.frame_set(7 if pose == "walk" else 1)
    bpy.context.view_layer.update()
    if pose == "raised":
        aim_joint(rig, "RightUpperArm", "RightLowerArm", (-.82, -.16, .55))
        aim_joint(rig, "RightLowerArm", "RightHand", (-.55, -.48, .65))
        aim_joint(rig, "LeftUpperArm", "LeftLowerArm", (.36, 0, -.94))
        aim_joint(rig, "LeftLowerArm", "LeftHand", (0, -1, -.03))
    elif pose == "crouch":
        hips = rig.pose.bones["Hips"]
        hips.matrix = Matrix.Translation((0, .107, -.235)) @ hips.matrix
        bpy.context.view_layer.update()
        for side, sign in [("Left",1), ("Right",-1)]:
            aim_joint(rig, side+"UpperLeg", side+"LowerLeg", (.16*sign, -.76, -.49))
            aim_joint(rig, side+"LowerLeg", side+"Foot", (-.02*sign, .49, -.78))
            aim_joint(rig, side+"Foot", side+"Toes", (.1*sign, -.95, -.21))
            aim_joint(rig, side+"UpperArm", side+"LowerArm", (.42*sign,-.45,-.73))
            aim_joint(rig, side+"LowerArm", side+"Hand", (.16*sign,-1,.27))
    elif pose == "toe":
        for side in ["Left", "Right"]:
            bone = rig.pose.bones[side+"Toes"]
            pivot = point(bone)
            bone.matrix = Matrix.Translation(pivot) @ Matrix.Rotation(-.36, 4, "X") @ Matrix.Translation(-pivot) @ bone.matrix
        bpy.context.view_layer.update()


def evaluated(obj):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    return points(obj.evaluated_get(depsgraph))


def report_pose(obj, rig, xyz, edges, tri, pose):
    set_pose(rig, pose)
    actual = evaluated(obj)
    deformed_lengths = np.linalg.norm(actual[edges[:, 0]] - actual[edges[:, 1]], axis=1)
    edges_ratio = deformed_lengths / xyz
    peak = int(np.argmax(edges_ratio))
    a, b, c = actual[tri[:, 0]], actual[tri[:, 1]], actual[tri[:, 2]]
    areas = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2.
    if not np.isfinite(actual).all() or min(areas) <= 1e-12:
        raise ValueError(f"Invalid mesh deformation in {pose}")
    return {
        "edge_ratio_p05_p50_p95": np.quantile(edges_ratio, [.05,.5,.95]).tolist(),
        "max_edge_ratio": float(edges_ratio[peak]),
        "max_ratio_edge_rest_and_pose_mm": [float(1000*xyz[peak]), float(1000*deformed_lengths[peak])],
        "max_absolute_edge_extension_mm": float(1000*np.max(deformed_lengths-xyz)),
        "area_under_1e8_m2": int(np.sum(areas < 1e-8)),
        "foot_z_min_m": float(actual[:, 2].min()),
    }


def tree(obj, xyz, select=None):
    obj.data.calc_loop_triangles()
    polygons = [tuple(triangle.vertices) for triangle in obj.data.loop_triangles
                if select is None or select(obj.data.polygons[triangle.polygon_index])]
    return BVHTree.FromPolygons([Vector(p) for p in xyz], polygons, all_triangles=True), len(polygons)


def dress_overlap(obj, sample, lod):
    # A coarse coverage screen. It counts intersecting face pairs, regardless
    # of depth or whether a pair is part of a fitting seam.
    label = {"near": "02 | Near game surfaces", "far": "03 | Far game surfaces"}[lod]
    silk = bpy.data.objects[label + " • Silk"]
    dressed, _ = tree(silk, evaluated(silk))
    recorded = {}
    for name, pieces in [("torso", lambda z: .98 < z < 1.47), ("foot", lambda z: z < .135)]:
        part, count = tree(obj, sample,
                           lambda polygon: all(pieces(sample[i,2]) for i in polygon.vertices))
        recorded[name] = {"sample_faces": count, "intersecting_pairs": len(part.overlap(dressed))}
    return recorded


def camera_setup():
    scene = bpy.context.scene
    data = bpy.data.cameras.new("Fit diagram orthographic")
    camera = bpy.data.objects.new("Fit diagram camera", data)
    scene.collection.objects.link(camera)
    data.type = "ORTHO"
    scene.camera = camera
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x = 580
    scene.render.resolution_y = 700
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    look = scene.display.shading
    look.light = "STUDIO"
    look.color_type = "MATERIAL"
    look.show_shadows = False
    look.show_cavity = True
    look.cavity_type = "BOTH"
    look.show_specular_highlight = True
    look.background_type = "WORLD"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Fitting review background")
    scene.world.color = (.079,.099,.13)
    scene.view_settings.view_transform = "Standard"
    return camera


def shoot(output, camera, name, offset, center, scale):
    scene = bpy.context.scene
    camera.data.ortho_scale = scale
    camera.location = Vector(center) + Vector(offset)
    camera.rotation_euler = (-Vector(offset)).to_track_quat("-Z","Y").to_euler()
    scene.render.filepath = str(output / (name + ".png"))
    bpy.ops.render.render(write_still=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--skip-views", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    output = args.output
    output.mkdir(exist_ok=True, parents=True)
    obj, source, rig = (bpy.data.objects[key] for key in [BODY,SOURCE,RIG])
    collection = bpy.data.collections[COLLECTION]
    assert collection.hide_viewport and collection.hide_render and obj.hide_render
    assert obj.modifiers[0].object == rig and len(rig.data.bones) == 91
    names = [bone.name for bone in rig.data.bones]
    weight = weights(obj, names)
    assert np.allclose(weight.sum(axis=1), 1, atol=1e-6)
    finger_names = [n for n in names if n.startswith(("Left","Right"))
                    and n[4 if n.startswith("Left") else 5:].startswith(("Thumb","Index","Middle","Ring","Little"))]
    assert len(finger_names) == 30 and all(weight[:, names.index(n)].max() > .1 for n in finger_names)
    collection.hide_viewport = False
    old_collection, = source.users_collection
    old_collection.hide_viewport = False
    for coll in bpy.context.scene.collection.children:
        coll.hide_viewport = coll.name.startswith(("05 |","06 |"))
    set_pose(rig, "bind")
    raw = points(obj)
    edges = np.array([edge.vertices[:] for edge in obj.data.edges])
    lengths = np.linalg.norm(raw[edges[:,0]] - raw[edges[:,1]], axis=1)
    old = points(source)
    old_lengths = np.linalg.norm(old[edges[:,0]] - old[edges[:,1]], axis=1)
    assert min(lengths) > 0 and min(old_lengths) > 0
    obj.data.calc_loop_triangles()
    triangles = np.array([tri.vertices[:] for tri in obj.data.loop_triangles])
    foot_center = {}
    for side in ["Left","Right"]:
        ankle = rig.data.bones[side+"Foot"].head_local
        def width_error(vertices):
            mask = (abs(vertices[:,2]-ankle.z)<.008) & (vertices[:,0]*ankle.x>0)
            return 1e3*abs(float(np.median(vertices[mask,0]))-ankle.x)
        foot_center[side] = {"old_ankle_x_offset_mm": width_error(old), "new_ankle_x_offset_mm": width_error(raw)}
    result = {"topology": topology(obj.data), "finger_groups": len(finger_names), "foot":foot_center,
        "edge_ratio_old_to_fit_p05_p50_p95": np.quantile(lengths/old_lengths,[.05,.5,.95]).tolist(),
        "bind_overlap": {lod: {"former":dress_overlap(source, old, lod),"registered":dress_overlap(obj,raw,lod)}
                         for lod in ["near","far"]},
        "poses": {pose:report_pose(obj, rig, lengths, edges, triangles, pose)
                  for pose in ["bind","raised","crouch","walk","toe"]}}
    (output/"review.json").write_text(json.dumps(result, indent=2)+"\n")
    print("FIT_REVIEW",json.dumps(result),flush=True)
    if args.skip_views:
        return

    camera = camera_setup()
    collection.hide_render = False
    old_collection.hide_render = False
    for coll in bpy.context.scene.collection.children:
        if coll not in [collection,old_collection]:
            coll.hide_render = True
    source.display_type = "SOLID"
    source.data.materials.clear()
    source.data.materials.append(obj.data.materials[0])
    directions = {"front": (0,-3,0), "side": (3,0,0), "back": (0,3,0)}
    for current, item in [("former",source),("registered",obj)]:
        source.hide_render = item != source
        obj.hide_render = item != obj
        set_pose(rig, "bind")
        for view, direction in directions.items():
            shoot(output,camera,current+"-"+view,direction,(0,-.014,.89),1.91)
    for pose in ["raised","crouch"]:
        set_pose(rig, pose)
        for view in ["front","side"]:
            shoot(output,camera,pose+"-"+view,directions[view],(0,-.02,.83),2.12)
    set_pose(rig, "bind")
    shoot(output,camera,"foot-detail",(2,-2,.45),(0,-.04,.119),.62)
    shoot(output,camera,"hand-detail",(2,-1.1,.4),(.29,-.18,.894),.24)


if __name__ == "__main__":
    main()
