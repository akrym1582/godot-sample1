"""Bake the real 0.35 garment cages with Blender Cloth, without runtime deps."""
import argparse
import hashlib
import json
from math import cos, pi, sin
from pathlib import Path
import sys

import bpy
from mathutils import Vector

# Blender and Godot map (X,Y,Z) to (X,Z,-Y) in the game's export.
def blender(point):
    return Vector((point[0], -point[2], point[1]))


def godot(point):
    return [round(point.x, 7), round(point.z, 7), round(-point.y, 7)]


def faces(indices):
    return list(zip(indices[::3], indices[1::3], indices[2::3]))


def mesh(name, verts, topology):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], topology)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def animate(obj, samples):
    obj.shape_key_add(name="Basis")
    keys = obj.data.shape_keys
    keys.use_relative = False
    for i, sample in enumerate(samples[1:], 1):
        key = obj.shape_key_add(name=f"Pose {i}")
        key.interpolation = 'KEY_LINEAR'
        key.data.foreach_set("co", [coordinate for point in sample for coordinate in point])
    keys.eval_time = 0
    keys.keyframe_insert("eval_time", frame=1)
    keys.eval_time = keys.key_blocks[-1].frame
    keys.keyframe_insert("eval_time", frame=len(samples))
    for curve in keys.animation_data.action.fcurves:
        for key in curve.keyframe_points:
            key.interpolation = 'LINEAR'


def capsule(a, b, radius):
    direction = (b - a).normalized()
    x = direction.cross(Vector((0, 1, 0))).normalized()
    if x.length < .01:
        x = direction.cross(Vector((1, 0, 0))).normalized()
    y = direction.cross(x)
    pieces = ([(a + radius * direction * sin(t), radius * cos(t)) for t in (-1.49, -.83, -.39, 0)] +
              [(b + radius * direction * sin(t), radius * cos(t)) for t in (0, .39, .83, 1.49)])
    return [center + (cos(j * pi / 4) * x + sin(j * pi / 4) * y) * ring
            for center, ring in pieces for j in range(8)]


def collider(name, samples, radius):
    rings = 8
    topology = [(i, i // 8 * 8 + (i + 1) % 8, i // 8 * 8 + (i + 1) % 8 + 8, i + 8)
                for i in range((rings - 1) * 8)]
    topology.extend((tuple(reversed(range(8))), tuple(range(56, 64))))
    animation = [capsule(*map(blender, pair), radius) for pair in samples]
    obj = mesh(name, animation[0], topology)
    animate(obj, animation)
    obj.modifiers.new("Moving surface clearance", "COLLISION")
    obj.collision.thickness_outer = .004
    obj.collision.cloth_friction = 7.


def cloth(name, frames, topology, initial, drive, pin_indices):
    timeline = []
    for frame in frames:
        posed = list(initial)
        for i in pin_indices:
            posed[i] = frame[drive][i]
        timeline.append(list(map(blender, posed)))
    obj = mesh(name, timeline[0], faces(topology))
    animate(obj, timeline)
    pins = obj.vertex_groups.new(name="Sewn support")
    pins.add(pin_indices, 1., 'REPLACE')
    modifier = obj.modifiers.new("Offline woven cloth", "CLOTH")
    settings = modifier.settings
    settings.vertex_group_mass = pins.name
    settings.quality = 8
    settings.mass = .19
    settings.tension_stiffness = 34.
    settings.compression_stiffness = 25.
    settings.shear_stiffness = 18.
    settings.bending_stiffness = .65
    settings.air_damping = 2.5
    modifier.collision_settings.distance_min = .004
    modifier.collision_settings.use_self_collision = True
    modifier.collision_settings.self_distance_min = .003
    modifier.point_cache.frame_start = 1
    modifier.point_cache.frame_end = len(frames)
    return obj


def simulate(scene, frame, garments):
    scene.frame_set(frame)
    graph = bpy.context.evaluated_depsgraph_get()
    return [[godot(vertex.co) for vertex in obj.evaluated_get(graph).data.vertices] for obj in garments]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("record", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--clip", action="append")
    parser.add_argument("--blend", type=Path, help="Save an editable scene for a single clip.")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    record = json.loads(args.record.read_text())
    assert record["schema"] == 1 and record["metres"] and record["fps"] == 30
    scene = bpy.context.scene
    master = Path(bpy.data.filepath)
    assert "Traveler • Tailored D contract" in bpy.data.texts, "Open the standard 91-bone master"
    gear = json.loads(bpy.data.texts["Traveler • Tailored D contract"].as_string())
    count = len(record["rest"])
    expected = [p for panel in gear["panels"] for p in panel["rest"]]
    assert len(expected) == count
    assert max(abs(x - y) for a, b in zip(expected, record["rest"]) for x, y in zip(a, b)) < .000002
    cache = {k: record[k] for k in ("schema", "fps", "metres", "basis", "cloth_sha256")}
    cache.update(master_sha256=hashlib.file_digest(master.open("rb"), "sha256").hexdigest(),
                 clips={}, hakama_clips={})
    for name in args.clip or record["clips"]:
        print("BAKE", name, flush=True)
        if args.blend and cache["clips"]:
            raise ValueError("--blend needs one --clip")
        frames = record["clips"][name]
        for collection in list(scene.collection.children):
            scene.collection.children.unlink(collection)
        for obj in list(scene.collection.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        scene.render.fps = record["fps"]
        scene.frame_start = 1
        scene.frame_end = len(frames)
        scene.frame_set(1)
        for side in range(2):
            for segment, radius in enumerate((.045, .032, .026)):
                collider(f"Arm {side} segment {segment}",
                         [f["arms"][side][segment:segment+2] for f in frames], radius)
        collider("Torso", [f["torso"] for f in frames], .119)
        for side in range(2):
            for segment, radius in enumerate((.075, .055)):
                collider(f"Leg {side} segment {segment}",
                         [f["legs"][side][segment:segment+2] for f in frames], radius)
        sleeve = cloth("Sleeves with open cuffs", frames, record["faces"], frames[0]["start"],
                       "pins", record["pinned"])
        hakama = cloth("Hakama: single ring", frames, record["hakama_faces"], frames[0]["hakama"],
                       "hakama", list(range(24)))
        take = [simulate(scene, k, (sleeve, hakama)) for k in range(1, len(frames)+1)]
        cache["clips"][name] = [pair[0] for pair in take]
        cache["hakama_clips"][name] = [pair[1] for pair in take]
        if args.blend:
            bpy.context.preferences.filepaths.save_version = 0
            bpy.ops.wm.save_as_mainfile(filepath=str(args.blend.resolve()), compress=True)
    args.output.write_text(json.dumps(cache, separators=(",", ":"), allow_nan=False))
    print("CLOTH_BAKE_PASS", args.output, flush=True)


if __name__ == "__main__":
    main()
