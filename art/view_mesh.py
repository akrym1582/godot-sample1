"""Open an unsaved wireframe inspection view of the posed Traveler.

blender --disable-autoexec art/Traveler.blend -P art/view_mesh.py -- 65
blender --disable-autoexec art/Traveler.blend -P art/view_mesh.py -- 409 --bare

Close without saving to discard the temporary display settings.
"""
import argparse
from math import sqrt
import sys

import bpy


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("frame", nargs="?", type=int, default=65)
    args.add_argument("--bare", action="store_true", help="Hide hair and separate facial details")
    options = args.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    scene = bpy.context.scene
    if "Face  /  cheeks and jaw" not in scene.objects or "Traveler" not in scene.objects:
        args.error("Open art/Traveler.blend first")
    if not scene.frame_start <= options.frame <= scene.frame_end:
        args.error(f"Frame must be in {scene.frame_start}..{scene.frame_end}")

    for obj in scene.objects:
        part = obj.get("part")
        if obj.type != "MESH" or not part:
            continue
        # Preserve the armature, shape keys and render settings.
        for mod in obj.modifiers:
            if mod.type == "SUBSURF":
                mod.show_viewport = False
        detail = part == "Face" and not obj.name.startswith(("Face  /", "Auricles"))
        if part in ("Crown", "Ponytail") or detail:
            obj.hide_set(options.bare)
    scene.frame_set(options.frame)
    render = scene.render
    aspect = render.resolution_x * render.pixel_aspect_x / (render.resolution_y * render.pixel_aspect_y)

    for area in bpy.context.screen.areas:
        if area.type != "VIEW_3D":
            continue
        space = area.spaces.active
        space.shading.type = "SOLID"
        space.shading.color_type = "SINGLE"
        space.shading.single_color = (.69, .77, .87)
        overlay = space.overlay
        overlay.show_overlays = True
        overlay.show_wireframes = True
        overlay.wireframe_threshold = 1.0
        overlay.wireframe_opacity = .67
        overlay.show_bones = overlay.show_extras = overlay.show_relationship_lines = False
        overlay.show_cursor = overlay.show_floor = overlay.show_object_origins = False
        overlay.show_outline_selected = False
        overlay.show_axis_x = overlay.show_axis_y = overlay.show_axis_z = False
        space.region_3d.view_perspective = "CAMERA"
        # Match Blender's camera zoom scale to the framing axis of the current lens.
        region = next(r for r in area.regions if r.type == "WINDOW")
        if min(region.width, region.height) > 0:
            ratio = region.width / region.height / aspect
            vertical = scene.camera.data.sensor_fit == "VERTICAL"
            fit = .89 * min(1, ratio if vertical else 1 / ratio)
            space.region_3d.view_camera_zoom = 50 * (2 * sqrt(fit) - sqrt(2))


if __name__ == "__main__":
    main()
