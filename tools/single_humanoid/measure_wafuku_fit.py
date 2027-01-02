"""Measure the editor suit without changing the rig or clothing."""
import argparse
import json
from pathlib import Path
import struct
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np
from scipy.spatial import ConvexHull

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_body import BODY, RIG, points, weights
from master_io import AXES
from review_fit_body import aim_joint, evaluated, point, set_pose, tree


def cross_section(vertices, triangles, height, *, tape=False):
    """Trace each closed horizontal intersection and return the largest loop."""
    segments = {}
    positions = {}
    below = vertices[triangles, 2] < height
    touching = triangles[np.any(below, axis=1) & ~np.all(below, axis=1)]
    for triangle in touching:
        crossings = {}
        for i, a in enumerate(triangle):
            b = triangle[(i + 1) % 3]
            u, v = vertices[a], vertices[b]
            if (u[2] < height) == (v[2] < height):
                continue
            crossings[tuple(sorted((a, b)))] = u + (v - u) * (height - u[2]) / (v[2] - u[2])
        if len(crossings) == 2:
            positions.update(crossings)
            a, b = crossings
            length = np.linalg.norm(crossings[b] - crossings[a])
            segments.setdefault(a, []).append((b, length))
            segments.setdefault(b, []).append((a, length))
    longest = (0.0, 0.0, 0.0)
    visited = set()
    for start in segments:
        if start in visited:
            continue
        frontier = [start]
        length = 0.0
        section = []
        while frontier:
            node = frontier.pop()
            if node in visited:
                continue
            visited.add(node)
            section.append(node)
            for adjacent, distance in segments[node]:
                length += distance
                if adjacent not in visited:
                    frontier.append(adjacent)
        perimeter = length / 2
        section_points = np.asarray([positions[node][:2] for node in section])
        if tape:
            if len(section_points) < 3:
                continue
            hull = ConvexHull(section_points)
            perimeter = float(hull.area)
        if perimeter > longest[0]:
            longest = (perimeter, *np.ptp(section_points, axis=0))
    if longest[0] <= 0.0:
        raise ValueError(f"No closed body section at {height:.3f} m")
    return longest if tape else longest[0]


def surface_mark(mesh, center, direction):
    direction = Vector(direction).normalized()
    p, _, _, _ = mesh.ray_cast(center, direction, .18)
    if p is None:
        raise ValueError(f"Could not locate the skin landmark at {center[:]} along {direction[:]}")
    return p


def chest_tape(vertices, triangles, height, trunk):
    edges = np.concatenate((triangles[:, :2], triangles[:, 1:], triangles[:, [2, 0]]))
    a, b = np.unique(np.sort(edges, axis=1), axis=0).T
    crosses = (vertices[a, 2] < height) != (vertices[b, 2] < height)
    a, b = a[crosses], b[crosses]
    u, v = vertices[a], vertices[b]
    fraction = (height - u[:, 2]) / (v[:, 2] - u[:, 2])
    trunk_weight = trunk[a] + fraction * (trunk[b] - trunk[a])
    sample = (u + fraction[:, None] * (v - u))[trunk_weight >= .65, :2]
    hull = ConvexHull(sample)
    return float(hull.area), *np.ptp(sample, axis=0)


def wrist_vertex(obj, neutral, rig, side, sign):
    # Mark the wrist once at bind, then follow that material point in the
    # posed mesh. The narrow stylized wrist may move away from its pivot.
    names = [bone.name for bone in rig.data.bones]
    w = weights(obj, names)
    forearm = np.array(rig.data.bones[side + "LowerArm"].head_local)
    wrist = np.array(rig.data.bones[side + "Hand"].head_local)
    axis = (wrist - forearm) / np.linalg.norm(wrist - forearm)
    outer = np.array([float(sign), 0., .4])
    outer -= outer.dot(axis) * axis
    outer /= np.linalg.norm(outer)
    offset = neutral - wrist
    along = offset @ axis
    wrist_weights = w[:, names.index(side + "LowerArm")] + w[:, names.index(side + "Hand")]
    band = np.flatnonzero((abs(along) < .023) & (wrist_weights > .7))
    if not len(band):
        raise ValueError("No weighted surface near the wrist landmark")
    desired = wrist - .008 * axis + .025 * outer
    return band[np.linalg.norm(neutral[band] - desired, axis=1).argmin()]


def fitting_measurements(obj, rig, *, tape=False):
    set_pose(rig, "bind")
    neutral = evaluated(obj)
    obj.data.calc_loop_triangles()
    triangles = np.array([t.vertices[:] for t in obj.data.loop_triangles])
    chest_pose = neutral
    if tape:
        # Move the arms out of the measuring plane while the trunk stays
        # neutral. A joined arm and torso contour overstates the chest tape.
        for side, sign in (("Left", 1), ("Right", -1)):
            aim_joint(rig, side + "UpperArm", side + "LowerArm", (sign, 0, -.25))
            aim_joint(rig, side + "LowerArm", side + "Hand", (sign, 0, -.25))
        chest_pose = evaluated(obj)
        set_pose(rig, "bind")
        trunk_names = ["Spine", "Chest", "UpperChest", "Neck", "LeftShoulder", "RightShoulder"]
        names = list(rig.data.bones.keys())
        trunk_weight = weights(obj, names)[:, [names.index(name) for name in trunk_names]].sum(axis=1)
    parts = {}
    for name, limits, choose in (
        ("chest", (1.23, 1.365 if tape else 1.37), max),
        ("waist", (1.08, 1.22), min),
        ("hip", (.84, 1.06), max),
    ):
        heights = np.linspace(*limits, 25) + 1e-6
        if tape and name == "chest":
            candidates = [(chest_tape(chest_pose, triangles, z, trunk_weight), z) for z in heights]
        else:
            candidates = [(cross_section(neutral, triangles, z, tape=tape), z) for z in heights]
        section, height = choose(candidates)
        circumference = section[0] if tape else section
        parts[name] = {"perimeter_cm": 100 * circumference, "height_cm": 100 * height}
        if tape:
            parts[name].update(width_cm=100 * section[1], depth_cm=100 * section[2])
    posed = rig.pose.bones
    neck_base = point(posed["Neck"]).lerp(point(posed["UpperChest"]), .14)
    neutral_tree, _ = tree(obj, neutral)
    c7 = surface_mark(neutral_tree, neck_base, (0, 1, .03))
    parts["stature_cm"] = 100 * float(np.ptp(neutral[:, 2]))
    parts["back_neck_to_floor_cm"] = 100 * (c7.z - float(neutral[:, 2].min()))
    for side, sign in (("Left", 1), ("Right", -1)):
        aim_joint(rig, side + "UpperArm", side + "LowerArm", (sign, 0, -1))
        aim_joint(rig, side + "LowerArm", side + "Hand", (sign, 0, -1))
    posed_points = evaluated(obj)
    mesh, _ = tree(obj, posed_points)
    c7 = surface_mark(mesh, neck_base, (0, 1, .03))
    for side, sign in (("Left", 1), ("Right", -1)):
        acromion = surface_mark(mesh, point(posed[side + "UpperArm"]), (sign * .32, .14, 1))
        wrist = Vector(posed_points[wrist_vertex(obj, neutral, rig, side, sign)])
        arm = point(posed[side + "LowerArm"]) - point(posed[side + "UpperArm"])
        parts[side] = {
            "shoulder_to_side_down_deg": float(np.degrees(np.arctan2(-arm.z, np.hypot(arm.x, arm.y)))),
            "yuki_via_shoulder_cm": 100 * ((c7 - acromion).length + (acromion - wrist).length),
            "yuki_straight_cm": 100 * (c7 - wrist).length,
        }
    set_pose(rig, "bind")
    return parts


def replay_deltas(directory):
    records = {}
    for path in sorted(directory.glob("motion*.*")):
        if not path.suffix[1:].isdigit():
            continue
        with path.open("rb") as source:
            arrays = []
            for dtype in ("<f4", "<f4", "<i4", "<f4", "<i4"):
                size, = struct.unpack("<I", source.read(4))
                payload = source.read(size)
                if len(payload) != size:
                    raise ValueError("Truncated garment replay: " + path.name)
                arrays.append(np.frombuffer(payload, dtype))
        names = json.loads(path.with_suffix(".bones").read_text())
        deltas, coat, coat_triangles, hakama, hakama_triangles = arrays
        cloth = {"coat": BVHTree.FromPolygons((coat.reshape(-1, 3) @ AXES.T).tolist(),
                                            coat_triangles.reshape(-1, 3).tolist(), all_triangles=True),
                 "hakama": BVHTree.FromPolygons((hakama.reshape(-1, 3) @ AXES.T).tolist(),
                                              hakama_triangles.reshape(-1, 3).tolist(), all_triangles=True)}
        records[path.name] = (names, deltas.reshape(len(names), 4, 3), cloth)
    return records


def garment_screen(obj, records):
    stored = points(obj) @ AXES
    result = {}
    for label, (names, deltas, cloth) in records.items():
        if len(names) != 91:
            raise ValueError("Expected the 91-bone runtime replay")
        w = weights(obj, names)
        pose = np.zeros_like(stored)
        for index, delta in enumerate(deltas):
            active = w[:, index] > 0
            pose[active] += (stored[active] @ delta[:3] + delta[3]) * w[active, index, None]
        body, _ = tree(obj, pose @ AXES.T)
        result[label] = {garment: len(body.overlap(surface)) for garment, surface in cloth.items()}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--replay", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    adult = bpy.data.objects[BODY]
    rig = bpy.data.objects[RIG]
    with bpy.data.libraries.load(str(args.previous), link=False) as (_, target):
        target.objects = [BODY]
    previous, = target.objects
    previous.modifiers[0].object = rig
    bpy.context.scene.collection.objects.link(previous)
    result = {name: fitting_measurements(obj, rig) for name, obj in (("previous", previous), ("adult", adult))}
    if args.replay:
        records = replay_deltas(args.replay)
        if len(records) != 8:
            raise ValueError("Expected four replay samples per LOD")
        result["garment_face_pairs"] = {name: garment_screen(obj, records)
                                        for name, obj in (("previous", previous), ("adult", adult))}
    args.output.write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    main()
