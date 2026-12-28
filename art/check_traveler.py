"""Inspect the Blender master in a fresh background session, without saving it.

blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P art/check_traveler.py
Optional arguments following -- are --contacts and the path of an alternate master.
"""
import argparse
from collections import defaultdict
from math import cos, radians, sin
from pathlib import Path
import sys

import bmesh
import bpy
import numpy as np
from mathutils.bvhtree import BVHTree


FACE = "Face  /  cheeks and jaw"
ROBE = "Kosode  /  folded shoulders"
COLLAR = "Kosode  /  crossed collar"
TRIM = "Haneri  /  undercollar"
TAIL = "Ponytail  /  cascading locks"
MOUTH = "Lips  /  smile"
EYES = ("Eyes  /  carmine L", "Eyes  /  carmine R")
LINERS = ("Kohl  /  swept liner L", "Kohl  /  swept liner R")
POSES = {
    1: "classic", 25: "match", 97: "profile", 121: "hero", 169: "Seated",
    241: "Reed", 265: "Vigil", 289: "Nocturne", 313: "Dawn", 1081: "Yuki",
    1177: "Leap", 1249: "Kick", 1321: "Guard", 1417: "Cut",
}


def check(ok, text):
    if not ok:
        raise ValueError(text)


def check_chart(uv):
    """Require convex quads with consistent winding and no overlap of their interiors."""
    quads = uv.astype(np.float64).reshape(-1, 4, 2)
    check(quads.min() >= 0 and quads.max() <= 1, "Portrait chart outside the unit tile")
    edges = np.roll(quads, -1, axis=1) - quads
    normals = edges[:, :, ::-1] * [-1, 1]
    turns = (normals * np.roll(edges, -1, axis=1)).sum(axis=2)
    check(np.all(turns > 0), "Degenerate or inverted corner on Portrait chart")

    # Only compare faces whose bounding boxes share a cell on the UV grid.
    low, high = quads.min(axis=1), quads.max(axis=1)
    cells = defaultdict(list)
    pairs = []
    for i, ((u, v), (s, t)) in enumerate(zip((low * 128).astype(int), (high * 128).astype(int))):
        others = set()
        for x in range(u, s + 1):
            for y in range(v, t + 1):
                members = cells[x, y]
                others.update(members)
                members.append(i)
        pairs.extend((j, i) for j in others)
    a, b = np.asarray(pairs, dtype=int).reshape(-1, 2).T
    active = np.all((low[a] < high[b]) & (low[b] < high[a]), axis=1)
    a, b = a[active], b[active]

    # If either polygon has a separating edge, the two may touch but share no area.
    def separated(i, j):
        delta = quads[j][:, None, :, :] - quads[i][:, :, None, :]
        side = np.einsum("ijkl,ijl->ijk", delta, normals[i])
        return (side.max(axis=2) <= 1e-14).any(axis=1)

    check(np.all(separated(a, b) | separated(b, a)), "Overlapping faces on Portrait chart")
    print("Portrait chart", len(quads), "convex UV quads, no overlaps")


def cage(obj):
    mesh = obj.data
    bm = bmesh.new()
    try:
        bm.from_mesh(mesh)
        check(all(e.is_manifold and e.is_contiguous for e in bm.edges), obj.name + " open edge")
        check(all(p.is_manifold for p in bm.verts), obj.name + " vertex link")
        check(all(len(f.verts) == 4 and f.calc_area() > 1e-15 for f in bm.faces), obj.name + " quad")
        print(obj.name, len(bm.verts), "vertices,", len(bm.faces), "closed quads")
        if obj.name != FACE:
            return
        check(len(bm.verts) - len(bm.edges) + len(bm.faces) == 2, "Head to obi Euler number")
        check(bm.calc_volume(signed=True) > 0, "Face normals")
        for attr, count, length in (("Orbit.L", 7, 68), ("Orbit.R", 7, 68), ("Orbicularis", 6, 72)):
            layer = bm.verts.layers.int[attr]
            for index in range(1, count + 1):
                ring = {v for v in bm.verts if v[layer] == index}
                check(len(ring) == length, f"{attr} ring {index} size")
                todo = [next(iter(ring))]
                seen = set()
                while todo:
                    v = todo.pop()
                    if v in seen:
                        continue
                    seen.add(v)
                    neighbors = {e.other_vert(v) for e in v.link_edges} & ring
                    check(len(neighbors) == 2, f"{attr} ring {index} branching")
                    todo.extend(neighbors - seen)
                check(seen == ring, f"{attr} ring {index} disconnected")
            print(attr, count, "rings x", length, "vertices")
    finally:
        bm.free()
    uv = np.empty(len(mesh.loops) * 2, dtype=np.float32)
    mesh.uv_layers["Portrait chart"].data.foreach_get("uv", uv)
    check_chart(uv)


def landmarks(objects, graph):
    # The pose and subdivision modifiers are disabled. Keep the evaluated
    # shape keys, even those driven by an expression or another key.
    def points(name):
        v = objects[name].evaluated_get(graph).data.vertices
        p = np.empty(len(v) * 3, dtype=np.float32)
        v.foreach_get("co", p)
        return p.reshape(-1, 3).astype(float) * 1000

    def centerline(name, rows, columns):
        return points(name).reshape(rows, columns, 3).mean(axis=0)

    mouth = centerline(MOUTH, 3, 33)
    eyes = [centerline(n, 27, 81) for n in EYES]
    widths = [abs(p[-1, 0] - p[0, 0]) for p in eyes]
    check(np.isclose(*widths, atol=.02), "Asymmetric eye widths")
    print("Eye width, mm", *[round(w, 3) for w in widths])
    tips = []
    for eye, liner in zip(eyes, LINERS):
        curve = points(liner)
        tip = curve[np.argmax(np.abs(curve[:, 0]))]
        tips.append(tip[2] - eye[0, 2])
    print("Front view, liner tip minus inner corner, mm", *[round(t, 3) for t in tips])
    print("Pitch / outer minus inner, L R / lip corners minus centre (mm)")
    for pitch in (30, 0, -34, -54):
        axis = (0, sin(radians(pitch)), cos(radians(pitch)))
        ends = [(p[-1] - p[0]) @ axis for p in eyes]
        corners = (mouth[[0, -1]].mean(axis=0) - mouth[16]) @ axis
        print(f"{pitch:+3d}  {ends[0]:+7.3f}  {ends[1]:+7.3f}  {corners:+7.3f}")
        check(np.isclose(*ends, atol=.02), "Asymmetric eye tilt")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--contacts", action="store_true")
    parser.add_argument("path", type=Path, nargs="?", default=Path(__file__).with_name("Traveler.blend"))
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    check(bpy.app.background and "Traveler" not in bpy.data.objects, "Use -b --factory-startup")
    with bpy.data.libraries.load(str(args.path.resolve())) as (_, data):
        data.objects = ["Traveler", FACE, ROBE, COLLAR, TRIM, TAIL, MOUTH, *EYES, *LINERS]
    scene = bpy.context.scene
    check(all(o is not None for o in data.objects), "Missing one or more Traveler objects")
    obs = {o.name: o for o in data.objects}
    for obj in obs.values():
        scene.collection.objects.link(obj)
        for mod in obj.modifiers:
            mod.show_viewport = False
    check(len(obs["Traveler"].data.bones) == 51, "Armature")
    for name in (FACE, ROBE):
        cage(obs[name])
    scene.frame_set(1)
    graph = bpy.context.evaluated_depsgraph_get()
    graph.update()
    landmarks(obs, graph)
    if args.contacts:
        for name in (FACE, ROBE, COLLAR, TRIM):
            obj = obs[name]
            check(obj.matrix_world.is_identity, name + " is outside model space")
            for mod in obj.modifiers:
                mod.show_viewport = True
                if mod.type == "SUBSURF":
                    mod.levels = min(2, mod.render_levels)
    for frame, tag in POSES.items():
        scene.frame_set(frame)
        graph.update()
        for name, prefix in ((ROBE, "Drape · "), (TAIL, "Fall · ")):
            controls = obs[name].data.shape_keys.key_blocks
            tags = POSES.values() if name == ROBE else ("Leap", "Kick", "Guard", "Cut")
            for pose in tags:
                key = controls[prefix + pose]
                check(abs(key.value - float(pose == tag)) < 1e-5,
                      f"Frame {frame} {key.name} at {key.value}")
        if args.contacts:
            skin = BVHTree.FromObject(obs[FACE], graph)
            for name in (ROBE, COLLAR, TRIM):
                cloth = BVHTree.FromObject(obs[name], graph)
                check(not skin.overlap(cloth), f"Contact at {frame} with {name}")
            print("Clear", frame, tag, flush=True)
    print("Checked", len(POSES), "held poses. Contacts", args.contacts)


if __name__ == "__main__":
    main()
