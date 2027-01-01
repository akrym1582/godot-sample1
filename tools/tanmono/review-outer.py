"""Save a sewn A/B authoring file, then render both fits in matched poses."""
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wear import hide_artist_kosode, insert


def main():
    out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    reference = insert(out / "reference", "Straight-grain test")
    recut = insert(out / "cut", "Tapered outside test")
    hide_artist_kosode()
    for collection in (reference, recut):
        for obj in collection.objects:
            obj["study_only"] = True

    scene = bpy.context.scene
    scene.frame_set(1)
    reference.hide_render = True
    reference.hide_viewport = True
    if "--render-only" not in sys.argv:
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(out / "Traveler-Tanmono-Outer.blend"), compress=True)
    if "--save-only" in sys.argv:
        return

    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 680
    scene.render.resolution_y = 640
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 95
    camera = bpy.data.objects.new("Matched fitting camera", bpy.data.cameras.new("Matched fitting"))
    scene.collection.objects.link(camera)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 1.34
    for marker in scene.timeline_markers:
        marker.camera = None
    targets = {1:1.21, 169:.80, 1177:1.27}
    selected = [int(arg.split("=",1)[1]) for arg in sys.argv if arg.startswith("--pose=")]
    for frame in selected or (1, 169):
        scene.frame_set(frame)
        scene.camera = camera
        target = Vector((0., 0., targets[frame]))
        for view, displacement in (
            ("front", Vector((0., -4., 0.))),
            ("side", Vector((-4., 0., 0.))),
            ("back", Vector((0., 4., 0.))),
        ):
            if frame != 1 and view == "back":
                continue
            camera.location = target + displacement
            camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
            for name, visible in (("reference", reference), ("cut", recut)):
                reference.hide_render = reference != visible
                reference.hide_viewport = reference != visible
                recut.hide_render = recut != visible
                recut.hide_viewport = recut != visible
                scene.render.filepath = str(out / f"{name}-{frame}-{view}.jpg")
                bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
