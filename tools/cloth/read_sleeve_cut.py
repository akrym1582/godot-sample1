"""Extract the three unposed material keys from a saved comparison collection."""

from pathlib import Path
import sys
import bpy
import numpy as np

path, out = map(Path, sys.argv[-2:])
with bpy.data.libraries.load(str(path.resolve()), link=False) as (src, dst):
    assert len(src.collections) == 1
    dst.collections = src.collections
collection = dst.collections[0]
assert len(collection.objects) == 1
obj = collection.objects[0]
assert obj.type == "MESH" and obj.modifiers[-1].type == "SOLIDIFY"
assert abs(obj.modifiers[-1].thickness - 0.00094) < 0.00001
for ease in (0, 55, 92):
    name = f"Elbow ease {ease} mm" if ease else "Original spread"
    key = obj.data.shape_keys.key_blocks[name]
    points = np.array([tuple(v.co) for v in key.data])
    assert np.isfinite(points).all()
    np.save(out / f"spread-{ease}.npy", points[:, [0, 2, 1]] * (1, 1, -1))
    w = abs(points[:, 0])
    for side in "LR":
        metrics = []
        for attr in ("Sodetsuke", "Sodeguchi", "Sodeshita", "Furi"):
            sel = np.array([v.value for v in obj.data.attributes[f"{attr}.{side}"].data], bool)
            metrics.append(
                (np.min(w[sel]), np.max(w[sel]), np.min(points[sel, 2]), np.max(points[sel, 2]))
            )
        print(ease, side, "seam / cuff / bottom / open return [x min/max, height min/max] mm")
        print(np.round(1000 * np.array(metrics), 1))
