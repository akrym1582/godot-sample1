"""Use Blender to sample the rendered sleeve and skin using captured joint axes."""
import csv
import math
from pathlib import Path
import sys

from mathutils.bvhtree import BVHTree
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from inspect_transfer import records

TICKS = (149, 203, 218, 246, 254, 260, 267, 291, 342)
MODES = ("d", "plane", "fit", "moderate", "shaft", "base", "light", "mild", "strong", "tailored", "crown")


def unit(vector):
    return vector / np.linalg.norm(vector)


def surface(vertices, faces):
    return BVHTree.FromPolygons(vertices.tolist(), faces.tolist(), all_triangles=True)


def ray(tree, origin, direction):
    distance = tree.ray_cast(origin.tolist(), direction.tolist(), .22)[3]
    return math.nan if distance is None else distance * 1000.


def sample(joints, trees):
    for side in range(2):
        shoulder, elbow, wrist = joints[side * 3:side * 3 + 3]
        upper, lower = elbow - shoulder, wrist - elbow
        for name, origin, axis in (
            ("mid", (shoulder + elbow) * .5, upper),
            ("elbow", elbow, unit(upper) + unit(lower)),
            ("fore", (elbow + wrist) * .5, lower),
        ):
            axis = unit(axis)
            outward = np.array([1 - 2 * side, 0, 0])
            outward = unit(outward - axis * (outward @ axis))
            depth = unit(np.cross(axis, outward))
            for angle in range(-90, 91, 5):
                radians = math.radians(angle)
                direction = outward * math.cos(radians) + depth * math.sin(radians)
                yield [side, name, angle, *[round(ray(tree, origin, direction), 3) for tree in trees]]


def main(folder):
    with (folder / "rays.csv").open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["lod", "tick", "mode", "side", "section", "angle", "skin", "draw", "cage"])
        for lod in ("near", "far"):
            for tick in TICKS:
                baseline = None
                for mode in MODES:
                    path = folder / f"{mode}-{lod}{tick}"
                    if not path.exists():
                        continue
                    joints, skin, body, cloth, faces, cage, cage_faces = records(path, "f3 f3 i3 f3 i3 f3 i3")
                    if baseline is None:
                        baseline = joints
                    delta_mm = np.max(abs(joints - baseline)) * 1000.
                    print("POSE", path.name, "difference_mm", delta_mm)
                    assert delta_mm < .2, "input poses differ"
                    trees = [surface(skin, body), surface(cloth, faces), surface(cage, cage_faces)]
                    for row in sample(joints, trees):
                        writer.writerow([lod, tick, mode, *row])


if __name__ == "__main__":
    main(Path(sys.argv[-1]) if "--" in sys.argv else Path.cwd())
