"""Bake a spread-space metric using the original shared sleeve topology."""

import json
from pathlib import Path
import sys

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

work, destination = map(Path, sys.argv[1:3])
poses = (
    [json.loads(row) for row in Path(sys.argv[3]).read_text().splitlines()] if len(sys.argv) > 3 else []
)
surface = json.loads(Path("avatar/cloth/traveler-continuous-study.json").read_text())
cut = json.loads(Path("art/cloth/spread-cut.json").read_text())
source = np.load(work / "pattern-near.npz")
spread = np.load(work / "spread-92.npy")
lookup = {int(vertex): i for i, vertex in enumerate(np.load(work / "near-shell.npy"))}
assert len(lookup) == len(spread) == len(source["points"])


def paths(points, faces, roots):
    edges = np.concatenate([faces[:, [i, i - 1]] for i in range(3)])
    edges = np.unique(np.sort(edges, axis=1), axis=0)
    lengths = np.linalg.norm(points[edges[:, 0]] - points[edges[:, 1]], axis=1)
    assert np.min(lengths) > 0
    graph = coo_matrix((lengths, edges.T), shape=(len(points), len(points))).tocsr()
    return dijkstra(graph, directed=False, indices=roots)


result = []
for side, panel in enumerate(surface["panels"]):
    assert cut[side]["ease"] == 92
    ids = np.array([lookup[i] for i in panel["native_sites"]])
    points = spread[ids]
    faces = np.array(panel["triangles"]).reshape(-1, 3)
    roots = np.flatnonzero(np.array(panel["pin_sites"]) >= 0)
    crown = cut[side]["crown"]
    assert source["mask"][2 + side, ids[crown]].all()
    a, b, c = points[faces].transpose(1, 0, 2)
    areas = np.linalg.norm(np.cross(b - a, c - a), axis=1) * 0.5
    assert areas.min() > 1e-8
    proxy = paths(points, faces, roots)
    fine = paths(spread, source["faces"], ids[roots])[:, ids]
    assert np.isfinite(fine).all() and np.isfinite(proxy).all()
    # Same paths as in fit_sleeve_cut, measured before dressing. Preserve the
    # shorter of the two bounds on the rim so a coarse detour cannot add ease.
    # Translate and rotate the existing arc onto the cuff. Retaining the
    # posed sample spacing instead pre-stretches even the motionless rim.
    arc = points[crown]
    target = np.array(panel["rest"])[crown]
    x, y = arc - arc.mean(0), target - target.mean(0)
    left, _, right = np.linalg.svd(x.T @ y)
    rotation = left @ np.diag([1, 1, np.sign(np.linalg.det(left @ right))]) @ right
    fitted = x @ rotation + target.mean(0)
    assert np.allclose(x @ x.T, (fitted - target.mean(0)) @ (fitted - target.mean(0)).T)
    result.append(
        dict(
            supports=[[i, *p.round(8).tolist()] for i, p in zip(crown, fitted)],
            material=points.round(8).tolist(),
            area=areas.round(10).tolist(),
            reach=[
                [int(roots[i]), round(float(proxy[i, j]), 7)] for j, i in enumerate(proxy.argmin(axis=0))
            ],
            routes=[
                [
                    j,
                    [
                        [int(k), round(float(min(proxy[i, j], fine[i, j])), 7)]
                        for i, k in enumerate(roots)
                    ],
                ]
                for j in crown
            ],
        )
    )
    # Reconstruct the measured rigid wrist transform from all sampled rim
    # points, independently of the re-cut upper arc. Do not apply slide.
    if poses:
        rim = np.flatnonzero(panel["cuff"])
        bind = np.array(panel["rest"])[rim]
        centered = bind - bind.mean(0)
        bounds = np.minimum(proxy[:, crown], fine[:, crown])
        deficits = []
        for row in poses:

            def sample(field, ids):
                return np.array([row[field][str(side * len(points) + k)] for k in ids])

            tips = sample("open", rim)
            seam = sample("pin", roots)
            u, _, v = np.linalg.svd(centered.T @ (tips - tips.mean(0)))
            assert np.allclose(centered @ u @ v + tips.mean(0), tips, atol=1e-5)
            end = (fitted - bind.mean(0)) @ u @ v + tips.mean(0)
            axis = np.array(row["axis"][side])
            elbow = np.array(row["limb"][side][1])
            radial = (seam - elbow) - np.outer((seam - elbow) @ axis, axis)
            via = elbow + 0.066 * radial / np.maximum(np.linalg.norm(radial, axis=1)[:, None], 1.0e-6)
            straight = np.linalg.norm(seam[:, None] - end, axis=-1)
            around = np.linalg.norm(via - seam, axis=-1)[:, None] + np.linalg.norm(
                via[:, None] - end, axis=-1
            )
            deficits.append([row["tick"], (straight - bounds).max(), (around - bounds).max()])
        values = np.array(deficits)
        print("Samples, worst direct and elbow deficit in mm", len(values), 1000 * values[:, 1:].max(0))
        for lo, hi in [(0, 15), (15, 102), (160, 228), (228, 250), (250, 311), (311, 360)]:
            sub = values[(values[:, 0] >= lo) & (values[:, 0] < hi)]
            if len(sub):
                print(lo, hi, np.round(1000 * sub[:, 1:].max(0), 2))
    print(side, len(faces), "triangles", round(areas.sum(), 6), "square metres on reduced surface")
destination.write_text(json.dumps(result, separators=(",", ":")) + "\n")
