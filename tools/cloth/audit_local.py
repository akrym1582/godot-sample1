"""Audit both skins using paired samples recorded by tests/sleeve_fabric.gd."""

import json
import sys
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

work, lod, trace = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
ticks = [0, 14, 77, 156, 227, 228, 229, 233, 254, 255, 256, 257, 316, 380, 419]
surface = json.loads(Path("avatar/cloth/traveler-continuous-study.json").read_text())
pattern = np.load(work / f"pattern-{lod}.npz")
spread = np.load(work / "spread-92.npy")
if lod == "far":
    # Far only has the decimated standing coordinates. Estimate spread
    # lengths by assigning the closest four originals in the standing pose.
    d, i = cKDTree(np.load(work / "pattern-near.npz")["points"]).query(pattern["points"], k=4)
    weights = 1 / np.maximum(d, 1e-5) ** 2
    spread = (spread[i] * weights[:, :, None]).sum(1) / weights.sum(1)[:, None]
    print("Estimated far material coordinates, not native lengths")
ids = {int(v): k for k, v in enumerate(np.load(work / f"{lod}-shell.npy"))}
order = np.array([ids[row[0]] for row in surface[lod]])
samples = np.fromfile(trace, dtype="<f4").reshape(len(ticks), len(order), 2, 3)
assert np.isfinite(samples).all()
lookup = np.full(len(spread), -1)
lookup[order] = np.arange(len(order))
faces = lookup[pattern["faces"]]
faces = faces[(faces >= 0).all(axis=1)]
edges = np.unique(np.sort(np.vstack([faces[:, [j, j - 1]] for j in range(3)]), axis=1), axis=0)
a, b = edges.T
material = spread[order]
ref = np.linalg.norm(material[a] - material[b], axis=1)


def area(p):
    x, y, z = p[faces].transpose(1, 0, 2)
    return 0.5 * np.linalg.norm(np.cross(y - x, z - x), axis=1)


base = area(material)
assert ref.min() > 0 and base.min() > 0


def p95(x):
    return round(float(np.percentile(x, 95)), 3)


d = abs(material[a] - material[b])
along = (d[:, 0] > 2 * d[:, 1]) & (ref > 0.005)
down = (d[:, 1] > 2 * d[:, 0]) & (ref > 0.005)
print("tick [(p95, maximum ratio edge rest/actual mm) <=5mm, >5mm]")
print(len(edges), "edges and", len(faces), "triangles per side of the fabric")
for tick, pair in zip(ticks, samples):
    # Absolute distances on both actual faces, each compared with the
    # single material midsurface. Split short edges instead of removing them.
    distance = np.linalg.norm(pair[a] - pair[b], axis=2)
    stretch = distance / ref[:, None]
    areas = np.stack([area(face) for face in pair.transpose(1, 0, 2)], axis=1)
    relative = areas / base[:, None]
    thick = np.linalg.norm(pair[:, 0] - pair[:, 1], axis=1) * 1000
    stats = []
    for mask in (ref <= 0.005, ref > 0.005):
        r, c = np.unravel_index(np.where(mask[:, None], stretch, -1).argmax(), stretch.shape)
        stats.append(
            (p95(stretch[mask]), round(float(ref[r] * 1000), 2), round(float(distance[r, c]) * 1000, 2))
        )
    line, layer = np.unravel_index((distance - ref[:, None]).argmax(), distance.shape)
    print(
        tick,
        stats,
        "max gain edge",
        round(float(ref[line]) * 1000, 2),
        round(float(distance[line, layer]) * 1000, 2),
        "along/down",
        p95(stretch[along]),
        p95(stretch[down]),
        "max gain mm",
        round(float((distance - ref[:, None]).max() * 1000), 2),
        "area m2",
        round(float(areas.sum() / 2), 3),
        "area p95",
        p95(relative),
        "low/flat",
        int((relative < 0.25).sum()),
        int((relative < 0.04).sum()),
        "thickness mm",
        np.percentile(thick, [5, 50, 95]).round(3),
    )
