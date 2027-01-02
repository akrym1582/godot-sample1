"""Compare the older and MPFB-based fitting forms with matching cameras."""
import argparse
import json
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_body import BODY, COLLECTION, RIG, points, weights
from measure_wafuku_fit import fitting_measurements, garment_screen, replay_deltas
from review_adult_form import reference_suit
from review_fit_body import camera_setup, dress_overlap, evaluated, set_pose, shoot


def sample(obj, rig, pose):
    set_pose(rig, pose)
    coordinates = points(obj)
    live = evaluated(obj)
    edges = np.array([edge.vertices[:] for edge in obj.data.edges])
    a, b = edges.T
    lengths = np.linalg.norm(coordinates[a] - coordinates[b], axis=1)
    stretched = np.linalg.norm(live[a] - live[b], axis=1)
    valid = lengths > .001
    assert np.isfinite(live).all()
    return {
        "edge_extension_p95_mm": float(1000 * np.quantile((stretched - lengths)[valid], .95)),
        "edge_ratio_p95": float(np.quantile(stretched[valid] / lengths[valid], .95)),
        "garments": {lod: dress_overlap(obj, live, lod) for lod in ("near", "far")},
    }


def review(args):
    body, rig = bpy.data.objects[BODY], bpy.data.objects[RIG]
    scene = bpy.context.scene
    form = bpy.data.collections[COLLECTION]
    with bpy.data.libraries.load(str(args.previous), link=False) as (_, target):
        target.objects = [BODY]
    previous, = target.objects
    previous.modifiers[0].object = rig
    form.objects.link(previous)
    for collection in scene.collection.children:
        collection.hide_viewport = False
        collection.hide_render = collection != form
    active = bpy.context.view_layer
    for layer in scene.view_layers:
        layer.use = layer == active
    for child in active.layer_collection.children:
        child.exclude = False
    forms = (("previous", previous), ("adult", body))
    result = {}
    names = list(rig.data.bones.keys())
    for name, obj in forms:
        result[name] = {
            "measurements": fitting_measurements(obj, rig, tape=True),
            "pose_checks": {name: sample(obj, rig, name) for name in ("bind", "walk", "raised", "crouch")},
            "unweighted": int((weights(obj, names).sum(axis=1) < .99).sum()),
        }
    if args.replay:
        records = replay_deltas(args.replay)
        assert len(records) == 8
        for name, obj in forms:
            result[name]["replay_intersection_pairs"] = garment_screen(obj, records)
    (args.out / "fit-review.json").write_text(json.dumps(result, indent=2) + "\n")
    if args.measure_only:
        return

    camera = camera_setup()
    scene.display.shading.show_specular_highlight = False
    scene.render.resolution_x = 640
    scene.render.resolution_y = 820
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 92
    guide = reference_suit(rig, args.obj, args.target)
    for label, obj in (*forms, ("reference", guide)):
        for item in (previous, body, guide):
            item.hide_render = item != obj
        set_pose(rig, "bind")
        for angle, offset in (("front", (0,-3,0)), ("side", (3,0,0)), ("rear", (0,3,0))):
            shoot(args.out, camera, label + "-" + angle, offset, (-.01,-.03,.87), 1.94)
        if obj == guide:
            continue
        for pose, offset in (("walk", (2,-3,.1)), ("raised", (0,-3,0)), ("crouch", (3,-1,0))):
            set_pose(rig, pose)
            shoot(args.out, camera, label + "-" + pose, offset, (-.01,-.03,.88), 2.)
        set_pose(rig, "bind")
        shoot(args.out, camera, label + "-shoulder", (2,-3,.09), (-.01,-.03,1.37), .62)
        shoot(args.out, camera, label + "-hip", (2,3,.06), (-.01,.005,.99), .64)
        for lod, collection in (("near", "02 | Near game surfaces"), ("far", "03 | Far game surfaces")):
            c = bpy.data.collections[collection]
            c.hide_render = False
            for part in c.objects:
                part.hide_render = not part.name.endswith("Silk")
            for pose, offset in (("bind", (2,-3,.02)), ("walk", (2,3,.02))):
                set_pose(rig, pose)
                shoot(args.out, camera, label + "-fit-" + lod + "-" + pose, offset, (-.01,-.03,1.08), 1.27)
            c.hide_render = True
    if args.motion_to:
        args.motion_to.mkdir(parents=True, exist_ok=True)
        guide.hide_render = True
        scene.render.resolution_x = 440
        scene.render.resolution_y = 560
        for label, obj in forms:
            previous.hide_render = previous != obj
            body.hide_render = body != obj
            set_pose(rig, "walk")
            start, end = rig.animation_data.action.frame_range
            for frame in range(int(start), int(end) + 1):
                scene.frame_set(frame)
                shoot(args.motion_to, camera, f"{label}-{frame - int(start):03d}",
                      (2,-3,.04), (-.01,-.03,.88), 2.)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous", type=Path)
    parser.add_argument("obj", type=Path)
    parser.add_argument("target", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--replay", type=Path)
    parser.add_argument("--measure-only", action="store_true")
    parser.add_argument("--motion-to", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    args.out.mkdir(exist_ok=True, parents=True)
    review(args)


if __name__ == "__main__":
    main()
