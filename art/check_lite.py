"""Compare the Traveler render budgets and check the lightweight model in Blender."""
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
ART = Path(__file__).resolve().parent
sys.path.insert(0, str(ART))
from check_traveler import (FACE, ROBE, HAKAMA, TRIM, COLLAR, POSES, cage, check,
                            check_motion, check_portrait_controls, landmarks)


def parts(scene):
    return [o for o in scene.objects if o.type == "MESH" and o.get("part")]


def inventory(objects):
    return {o.name: (tuple(g.name for g in o.vertex_groups),
                     tuple(k.name for k in o.data.shape_keys.key_blocks) if o.data.shape_keys else (),
                     tuple(l.name for l in o.data.uv_layers)) for o in objects}


def closed(mesh, name):
    indices = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("edge_index", indices)
    uses = np.bincount(indices, minlength=len(mesh.edges))
    check(len(uses) and np.all(uses == 2), name + " open or non-manifold edges")


def counts(scene):
    objects = parts(scene)
    print("All variants:", len(objects), "meshes,",
          sum(len(o.data.vertices) for o in objects), "vertices,",
          sum(len(o.data.polygons) for o in objects), "faces,",
          sum(len(o.data.loop_triangles) for o in objects), "triangles")
    # Match subdivision levels before counting, without rendering lights or props.
    for o in objects:
        for mod in o.modifiers:
            if mod.type == "SUBSURF":
                mod.levels = mod.render_levels
            mod.show_viewport = mod.show_render
    graph = bpy.context.evaluated_depsgraph_get()
    totals = {}
    for frame in (1, 121, 1081, 1680):
        scene.frame_set(frame)
        visible = [o for o in objects if o.visible_get() and not o.hide_render]
        raw = sum(len(o.data.loop_triangles) for o in visible)
        evaluated = sum(len(o.evaluated_get(graph).data.loop_triangles) for o in visible)
        totals[frame] = evaluated
        print(frame, len(visible), "parts,", raw, "base triangles,", evaluated, "evaluated", flush=True)
    return totals


def load(path):
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    return bpy.context.scene


def main():
    check(bpy.app.background, "Run in a separate background Blender process")
    lite = ART / "Traveler-Lite.blend"
    scene = load(lite)
    objects = scene.objects
    layout = inventory(parts(scene))
    check(len(layout) == 84 and len(objects["Traveler"].data.bones) == 51, "Missing parts or rig")
    print("Lite")
    reduced = counts(scene)
    scene.frame_set(1)
    graph = bpy.context.evaluated_depsgraph_get()
    cage(objects[FACE])
    for name in (FACE, ROBE, HAKAMA):
        closed(objects[name].evaluated_get(graph).data, name)
    for frame in POSES:
        scene.frame_set(frame)
        skin = BVHTree.FromObject(objects[FACE], graph)
        for name in (ROBE, COLLAR, TRIM):
            check(not skin.overlap(BVHTree.FromObject(objects[name], graph)),
                  f"Contact at {frame} with {name}")
    print("Skin and collar clear in", len(POSES), "poses", flush=True)
    for obj in parts(scene):
        for mod in obj.modifiers:
            mod.show_viewport = False
    scene.frame_set(1)
    graph.update()
    landmarks(objects, graph)
    check_portrait_controls(objects, graph)
    check_motion(lite)

    if "--compare" in sys.argv:
        scene = load(ART / "Traveler.blend")
        check(layout == inventory(parts(scene)), "Part, weight group, shape key or UV names changed")
        print("Master")
        for frame, original in counts(scene).items():
            check(reduced[frame] < original, f"No reduction at {frame}")
            print(f"Frame {frame}: {100 * (1 - reduced[frame] / original):.2f}% fewer triangles")
    print("Traveler Lite PASS")


if __name__ == "__main__":
    main()
