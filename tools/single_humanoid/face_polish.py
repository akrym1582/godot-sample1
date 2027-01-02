"""Edit the standard Traveler's editable face and open/closed eye surfaces."""
import argparse
from functools import partial
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from master_io import bpy, get_values, np, selector
from round_eye_study import edit
from soft_face_study import ramp


def band(value, low, start, stop, high):
    return ramp(low, start, value) * (1. - ramp(stop, high, value))


def polish(points, strength):
    x, y, z = points.T
    result = points.copy()
    facing = ramp(.036, .069, -y)
    lateral = np.abs(x - .009)
    # Broaden the cheek below the existing cheekbone with a continuous
    # falloff above the jaw and away from the nose and eyelids.
    cheek = facing * band(lateral, .016, .031, .049, .071) * band(z, 1.535, 1.554, 1.577, 1.601)
    jaw = facing * band(lateral, .027, .043, .058, .081) * band(z, 1.490, 1.511, 1.538, 1.557)
    result[:, 1] -= strength * (.0038 * cheek + .00055 * jaw)
    result[:, 0] += strength * np.sign(x - .009) * (.0010 * cheek - .00155 * jaw)

    for center_x, center_z, side in ((-.0282, 1.6111, -1.), (.0494, 1.6101, 1.)):
        along = side * (x - center_x)
        height = z - center_z
        eye_band = band(height, -.021, -.010, .012, .023) * ramp(.050, .070, -y)
        end = band(along, .006, .016, .021, .031)
        center = band(along, -.018, -.008, .007, .018)
        # The shared field lowers the outer corner and rounds both lid
        # arches. The closed key gets the same field as its open basis.
        arch = np.clip(height / .011, -1., 1.)
        result[:, 2] += strength * eye_band * (.00088 * center * arch - .0019 * end)

    nose = (1. - ramp(.012, .025, lateral)) * band(z, 1.572, 1.580, 1.602, 1.614)
    result[:, 1] += strength * .0008 * nose * ramp(.071, .096, -y)
    return result


def lip_paint(mesh, lip, strength):
    layer = mesh.color_attributes["Paint"]
    colors = get_values(layer.data, "color", (len(mesh.vertices), 4))
    rgb = colors[lip, :3]
    luma = rgb @ np.array([.2126, .7152, .0722])
    colors[lip, :3] = rgb + .08 * strength * (luma[:, None] - rgb)
    layer.data.foreach_set("color", colors.ravel())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--strength", type=float, choices=[.65, 1.0], default=1.0)
    args = parser.parse_args(selector())
    if args.output.exists():
        raise ValueError("Use a new comparison Blender path.")
    transform = partial(polish, strength=args.strength)
    source_spans = json.loads(Path(__file__).with_name("face_polish_spans.json").read_text())
    for label, name in (("02 | Near game surfaces", "Traveler"), ("03 | Far game surfaces", "TravelFar")):
        spans = source_spans[name]
        for obj in bpy.data.collections[label].objects:
            part = obj.get("game_part")
            if part not in ("Skin", "Blink"):
                continue
            count = len(obj.data.vertices)
            allowed = np.zeros(count, dtype=bool)
            lip = np.zeros(count, dtype=bool)
            for key, (group, start, size) in spans.items():
                mouth = key in ("Lips  /  rouge", "Lips  /  smile", "Lip dew")
                skin = mouth or key == "Nostrils" or key.startswith(("Face  /  ", "Brows  /  "))
                if (part == "Blink" and group == 3) or (part == "Skin" and group == 2 and skin):
                    if start + size > count:
                        raise ValueError("Face span exceeds vertex count for " + obj.name)
                    allowed[start:start + size] = True
                if part == "Skin" and group == 2 and mouth:
                    lip[start:start + size] = True
            if not np.any(allowed) or (part == "Skin" and not np.any(lip)):
                raise ValueError("Missing face span for " + obj.name)
            edit(obj, allowed, transform)
            if part == "Skin":
                lip_paint(obj.data, lip, args.strength)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()), compress=True)


if __name__ == "__main__":
    main()
