"""Inspect the high-density Blender source in a fresh background session, without saving it.

blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P art/check_traveler.py
Optional arguments following -- are --contacts, --motion and the path of an alternate master.
Use --motion to open the complete scene and verify every frame in the four action clips.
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
STEEL = "Nuki  /  tempered steel"
HAKAMA = "Hakama  /  knife pleats"
SOLES = ("Soles  /  vermilion lacquer", "Soles  /  vermilion lacquer.001")
MOTION = ((1513, 1584, "Jump"), (1585, 1644, "Kick"),
          (1645, 1716, "Strike"), (1717, 1800, "Descent"))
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


def check_connected(vertices, label, *, ring=False):
    """Walk real edges, so coincident but unwelded panels cannot pass."""
    remaining = set(vertices)
    check(remaining, label + " empty")
    members = remaining.copy() if ring else None
    todo = [remaining.pop()]
    while todo:
        v = todo.pop()
        neighbors = {e.other_vert(v) for e in v.link_edges}
        if ring:
            check(len(neighbors & members) == 2, label + " branching")
        for other in neighbors & remaining:
            remaining.remove(other)
            todo.append(other)
    check(not remaining, f"{label} disconnected ({len(remaining)} vertices unreachable)")


def cage(obj):
    mesh = obj.data
    bm = bmesh.new()
    try:
        bm.from_mesh(mesh)
        check(all(e.is_manifold and e.is_contiguous for e in bm.edges), obj.name + " open edge")
        check(all(p.is_manifold for p in bm.verts), obj.name + " vertex link")
        check(all(len(f.verts) == 4 and f.calc_area() > 1e-15 for f in bm.faces), obj.name + " quad")
        check_connected(bm.verts, obj.name)
        print(obj.name, len(bm.verts), "vertices,", len(bm.faces), "closed quads, one component")
        if obj.name != FACE:
            return
        check(len(bm.verts) - len(bm.edges) + len(bm.faces) == 2, "Head to obi Euler number")
        check(bm.calc_volume(signed=True) > 0, "Face normals")
        for attr, count, length in (("Orbit.L", 7, 68), ("Orbit.R", 7, 68), ("Orbicularis", 6, 72)):
            layer = bm.verts.layers.int[attr]
            for index in range(1, count + 1):
                ring = {v for v in bm.verts if v[layer] == index}
                check(len(ring) == length, f"{attr} ring {index} size")
                check_connected(ring, f"{attr} ring {index}", ring=True)
            print(attr, count, "rings x", length, "vertices")
    finally:
        bm.free()
    uv = np.empty(len(mesh.loops) * 2, dtype=np.float32)
    mesh.uv_layers["Portrait chart"].data.foreach_get("uv", uv)
    check_chart(uv)


def points(obj, graph):
    vertices = obj.evaluated_get(graph).data.vertices
    values = np.empty((len(vertices), 3), dtype=np.float32)
    vertices.foreach_get("co", values.ravel())
    return values.astype(float) * 1000


def check_portrait_controls(obs, graph):
    """Check each signed control on the undeformed cage, in Blender coordinates."""
    rig = obs["Traveler"]
    fixed = [MOUTH, *EYES, *LINERS]
    neutral = {name: points(obs[name], graph) for name in (FACE, *fixed)}
    for key, axis, direction in (("Jaw Length", 2, -1), ("Nose Depth", 1, -1),
                                 ("Mouth Height", 2, 1)):
        check(rig.get(key) == 0., f"Unexpected default for {key}")
        for value in (-1., 1., 0.):
            rig[key] = value
            rig.update_tag()
            graph.update()
            delta = points(obs[FACE], graph) - neutral[FACE]
            extent = np.max(abs(delta))
            if value:
                peak = np.max(value * direction * delta[:, axis])
                check(2 < peak < 4 and abs(peak - extent) < .001, f"{key} direction or scale")
            else:
                check(extent < .001, f"{key} failed to return to neutral")
            for name in fixed:
                target = neutral[name].copy()
                if name == MOUTH and key == "Mouth Height":
                    target[:, 2] += 2.35 * value
                change = points(obs[name], graph) - target
                check(np.max(abs(change)) < .001, f"Unexpected {name} displacement from {key}")
        print(key, "both limits and neutral")


def check_steel(obj):
    """Measure the mune in local coordinates, independent of the sword's pose."""
    # 28 vertices per transverse section and two end-cap vertices. The narrow
    # pair straddles the back. The machi is 0.9 mm before section 3 at 45 mm.
    sections = np.array([v.co[:] for v in obj.data.vertices[:-2]]) * 1000
    ridge = sections.reshape(-1, 28, 3)[:, [0, -1]].mean(axis=1)
    start = ridge[3] - (ridge[3] - ridge[0]) * (.9 / (45 - 19))
    length = np.linalg.norm(ridge[-1] - start)
    axis = (ridge[-1] - start) / length
    offsets = ridge[3:] - start
    along = offsets @ axis
    normal = offsets - along[:, None] * axis
    depth = np.linalg.norm(normal, axis=1)
    apex = normal[depth.argmax()] / depth.max()
    arc = normal @ apex
    drift = np.abs(normal @ np.cross(axis, apex)).max()
    check(850 < length < 880 and 11 < arc.max() < 14, "Length or sori outside target")
    check(drift < .01 and arc.min() > -.01 and np.all(np.diff(along) > 0), "Blade plane")
    # Use separated samples to avoid quantisation noise at the finely spaced tip.
    step = np.unique(np.r_[np.arange(0, len(arc) - 2, 6), len(arc) - 1])
    slopes = np.diff(arc[step]) / np.diff(along[step])
    check(np.all(np.diff(slopes) < 0), "Unexpected reversal of the sword curvature")
    print(f"Blade {length:.2f} mm, sori {arc.max():.2f} mm, lateral drift {drift:.5f} mm")


def check_spread(rig):
    for stem in ("Elbow", "Hand"):
        left, right = (rig.pose.bones[stem + side].head for side in "LR")
        delta = (left.z - right.z) * 1000
        check(abs(delta) < .05, f"Uneven {stem} height in Yuki")
        print(f"Yuki {stem} L {left.z * 1000:.2f}, R {right.z * 1000:.2f} mm")


def low_edge(rows, mask, fraction):
    return mask & (rows[:, 2] < np.quantile(rows[mask, 2], fraction))


def local_height(verts, bone):
    # Remove rigid motion, including torso lean and head rotation.
    rest = np.asarray(bone.bone.matrix_local @ bone.matrix.inverted())
    return np.median(verts @ rest[2, :3]) + 1000 * rest[2, 3]


def check_boots(obs, graph, frame):
    for side in "LR":
        calf = BVHTree.FromObject(obs["Legs  /  " + side], graph)
        boot = BVHTree.FromObject(obs["Laced  /  calf " + side], graph)
        check(not calf.overlap(boot), f"Leg through boot {side} at {frame}")


def check_motion(path):
    bpy.ops.wm.open_mainfile(filepath=str(path.resolve()), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    obs = scene.objects
    rig = obs["Traveler"]
    check(scene.frame_end == 1800 and scene.render.fps / scene.render.fps_base == 24,
          "Unexpected timeline or frame rate")
    check(all(i.packed_file for i in bpy.data.images if i.source == "FILE"), "External image")
    # Inspect the deformed control cage and soles before subdivision.
    meshes = [obj for obj in obs if obj.type == "MESH" and obj.get("part")]
    for obj in meshes:
        for mod in obj.modifiers:
            mod.show_viewport = mod.type == "ARMATURE"
    graph = bpy.context.evaluated_depsgraph_get()
    scene.frame_set(25)
    portrait = {n: points(obs[n], graph) for n in (FACE, MOUTH, *EYES, *LINERS)}
    for frame, camera in ((61, "Portrait A"), (65, "Portrait B"), (69, "Portrait C")):
        scene.frame_set(frame)
        check(scene.camera and scene.camera.name == camera, f"Portrait camera at {frame}")
        for name, neutral in portrait.items():
            check(np.max(abs(points(obs[name], graph) - neutral)) < .001,
                  f"Portrait pose changed on {name} at {frame}")
    for frame in POSES:
        scene.frame_set(frame)
        check_boots(obs, graph, frame)
    scene.frame_set(1081)
    check_spread(rig)
    check_steel(obs[STEEL])
    track = {}
    for name, parent, fraction in ((TAIL, "Head", .04), (ROBE, "Spine", .04), (HAKAMA, "Pelvis", .06)):
        p = points(obs[name], graph)
        mask = {TAIL: np.ones(len(p), dtype=bool), ROBE: p[:, 0] < -420, HAKAMA: p[:, 1] < -70}[name]
        ids = low_edge(p, mask, fraction)
        check(ids.any(), "Missing edge on " + name)
        track[name] = parent, ids
    heights = []
    for first, last, tag in MOTION:
        airborne = 0
        for frame in range(first, last + 1):
            scene.frame_set(frame)
            check(scene.camera and scene.camera.name.endswith(tag), f"Wrong camera at {frame}")
            check(obs[STEEL].hide_render == obs[STEEL].hide_viewport == (tag != "Strike"),
                  f"Sword visibility at {frame}")
            check_boots(obs, graph, frame)
            floor = min(points(obs[obj], graph)[:, 2].min() for obj in SOLES)
            jumping = 1534 < frame < 1552 or 1738 < frame < 1768
            check((floor > 1 if jumping else abs(floor) < .05), f"Sole at {frame} is {floor:.3f} mm")
            airborne += int(floor > 1)
            if frame in (1557, 1702, 1773):
                for eye in EYES:
                    # A rotation of the whole eye does not affect the distance between the rows.
                    rows = points(obs[eye], graph).reshape(27, 81, 3)
                    check(np.linalg.norm(rows[0] - rows[-1], axis=1).max() < .05,
                          f"Blink did not close {eye} at {frame}")
            if tag == "Descent":
                heights.append([local_height(points(obs[obj], graph)[ids], rig.pose.bones[parent])
                                for obj, (parent, ids) in track.items()])
        print(f"{tag} {first}–{last}, {airborne} airborne frames", flush=True)
    motion = np.array(heights) - heights[0]
    # The landing stance has a different foot turnout. Check the decay relative to
    # each part's excursion, without requiring identical shapes at the two ends.
    check(np.isfinite(motion).all(), "Non-finite displacement")
    print("Final rise in mm", motion[-1].round(3).tolist(), flush=True)
    check(np.max(abs(motion[-1])) < 1 and np.max(abs(motion[-5:])) < 6,
          "Incomplete settling at the end of the jump")
    for n, values, minimum in zip(track, motion.T, (230, 200, 65)):
        check(values[1766 - 1717] > minimum and values.max() > minimum, n + " missing lift in descent")
        print(f"{n} peak lift {values.max():.1f} mm at {1717 + values.argmax()}")
    check(1768 < 1717 + motion[:, 0].argmax() < 1775, "Hair should peak after contact")


def landmarks(objects, graph):
    # The pose and subdivision modifiers are disabled. Keep the evaluated
    # shape keys, even those driven by an expression or another key.
    def centerline(name, rows, columns):
        return points(objects[name], graph).reshape(rows, columns, 3).mean(axis=0)

    mouth = centerline(MOUTH, 3, 33)
    eyes = [centerline(n, 27, 81) for n in EYES]
    widths = [abs(p[-1, 0] - p[0, 0]) for p in eyes]
    check(np.isclose(*widths, atol=.02), "Asymmetric eye widths")
    print("Eye width, mm", *[round(w, 3) for w in widths])
    # Sample the midsagittal profile in the same local space as the shape
    # controls. Use a forward/downward tangent for the turn beneath the chin.
    x, front, up = points(objects[FACE], graph).T * np.array([[1.], [-1.], [1.]])
    eye_z = np.mean([eye[40, 2] for eye in eyes])
    lip_z = mouth[16, 2]
    bridge = (abs(x) < 4) & (up > lip_z + 12) & (up < eye_z - 5)
    jaw = (abs(x) < 9) & (front > 70) & (up > lip_z - 60) & (up < lip_z)
    check(bridge.any() and jaw.any(), "Missing nose or jaw profile")
    nose = np.argmax(np.where(bridge, front, -np.inf))
    chin = np.argmax(np.where(jaw, .31 * front - .95 * up, -np.inf))
    gap = -np.diff([eye_z, up[nose], lip_z, up[chin]])
    depth = -np.diff([front[nose], -mouth[16, 1], front[chin]])
    check((gap > 0).all() and (depth > 0).all(), "Inverted facial landmarks")
    print("Vertical gaps, eyes / nose / lips / chin (mm)", gap.round(2).tolist())
    print("Depth steps, nose / lips / chin (mm)", depth.round(2).tolist())
    tips = []
    for eye, liner in zip(eyes, LINERS):
        curve = points(objects[liner], graph)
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
    parser.add_argument("--contacts", action="store_true", help="Check face and robe at the 14 held poses")
    parser.add_argument("--motion", action="store_true", help="Check T-pose, sword and 288 action frames")
    parser.add_argument("path", type=Path, nargs="?", default=Path(__file__).with_name("Traveler-High.blend"))
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    check(bpy.app.background and "Traveler" not in bpy.data.objects, "Use -b --factory-startup")
    with bpy.data.libraries.load(str(args.path.resolve())) as (_, data):
        data.objects = ["Traveler", FACE, ROBE, HAKAMA, COLLAR, TRIM, TAIL, MOUTH, *EYES, *LINERS]
    scene = bpy.context.scene
    check(all(o is not None for o in data.objects), "Missing one or more Traveler objects")
    obs = {o.name: o for o in data.objects}
    for obj in obs.values():
        scene.collection.objects.link(obj)
        for mod in obj.modifiers:
            mod.show_viewport = False
    check(len(obs["Traveler"].data.bones) == 51, "Armature")
    for name in (FACE, ROBE, HAKAMA):
        cage(obs[name])
    scene.frame_set(1)
    graph = bpy.context.evaluated_depsgraph_get()
    graph.update()
    landmarks(obs, graph)
    check_portrait_controls(obs, graph)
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
    print("Checked", len(POSES), "held poses. Contacts", args.contacts, flush=True)
    if args.motion:
        check_motion(args.path)


if __name__ == "__main__":
    main()
