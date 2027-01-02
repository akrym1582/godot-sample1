"""Write an opt-in copy of the master from the guarded, unchanged-cut variant."""

import sys
import json
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "single_humanoid"))
from master_io import CLOTH, get_text, transform_points

source, destination = map(Path, sys.argv[sys.argv.index("--") + 1 : sys.argv.index("--") + 3])
if destination.exists() or destination.suffix != ".blend":
    raise ValueError("Provide a new output .blend")
stock = get_text(CLOTH)
candidate = json.loads(source.read_text())
original = np.vstack([p["rest"] for p in stock["panels"]])
for i, panel in enumerate(stock["panels"]):
    changed = candidate["panels"][i]
    mesh = bpy.data.objects[f"Sleeve {i} • Simulation"].data
    a = np.asarray(panel["rest"])
    b = np.asarray(changed["rest"])
    if len(mesh.vertices) != len(b) or len(b) != 165:
        raise ValueError("Unexpected cage")
    fixed = (np.array(panel["pin_sites"]) >= 0) | (np.array(panel["cuff"]) != 0)
    if not np.allclose(a[fixed], b[fixed], atol=1.0e-7, rtol=0.0):
        raise ValueError("Cuff or support changed")
    tri = np.array(panel["triangles"]).reshape(-1, 3)
    for offset in (0, np.array(panel["cut"]["offset"])):

        def normal(p):
            x, y, z = (p + offset)[tri].transpose(1, 0, 2)
            return np.cross(y - x, z - x)

        u, v = normal(a), normal(b)
        if np.any((u * v).sum(1) < 0.319 * (u * u).sum(1)):
            raise ValueError("Unsafe local fold")
    panel["rest"] = changed["rest"]
    panel["separation"] = changed["separation"]
    panel["cut"]["metric"]["hinges"] = changed["cut"]["metric"]["hinges"]
    mesh.vertices.foreach_set("co", transform_points(b, True).ravel())
    mesh.update()
# Independently reconstruct the render offset from the retained binding.
if "--paired" in sys.argv:
    delta = np.vstack([p["rest"] for p in stock["panels"]]) - original
    overrides = {edit[0]: edit[3] for edit in stock["far_rebind"]}
    for lod in ("near", "far"):
        draw = stock["panels"][0]["cut"][lod]
        for i, entry in enumerate(stock[lod]):
            if lod == "far" and i in overrides:
                entry = stock["near"][overrides[i]]
            shift = sum(delta[j] * (w / 65535.0) for j, w in zip(entry[2:10], entry[10:18]))
            draw[i] = (np.array(draw[i]) + np.rint(shift * 1.0e5).astype(int)).tolist()
if stock != candidate:
    raise ValueError("Unexpected change outside worn rest, separation, hinges or paired offsets")
text = bpy.data.texts[CLOTH]
text.clear()
text.write(json.dumps(stock, ensure_ascii=False, separators=(",", ":")))
bpy.ops.wm.save_as_mainfile(filepath=str(destination.resolve()), compress=True, copy=True)
