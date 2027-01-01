"""Bake a spread-space metric using the original shared sleeve topology."""

import json
from pathlib import Path
import sys

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

local = "--folds" in sys.argv
if local:
    sys.argv.remove("--folds")
work, destination = map(Path, sys.argv[1:3])
poses = (
    [json.loads(row) for row in Path(sys.argv[3]).read_text().splitlines()] if len(sys.argv) > 3 else []
)
surface = json.loads(
    (destination if local else Path("avatar/cloth/traveler-continuous-study.json")).read_text()
)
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


def hinge_chords(material, dressed, faces):
    """Transfer the fitted dihedral, not its incompatible cross-fold span."""

    def polar(x, a, b, v):
        t = x[b] - x[a]
        t /= np.linalg.norm(t)
        d = x[v] - x[a]
        axial = d @ t
        radial = d - axial * t
        radius = np.linalg.norm(radial)
        assert radius > 1e-8
        return axial, radius, radial / radius

    sharing = {}
    chords = []
    for face in faces:
        for k in range(3):
            a, b, v = np.roll(face, -k)
            edge = tuple(sorted((a, b)))
            if edge not in sharing:
                sharing[edge] = v
                continue
            w = sharing[edge]
            cosine = polar(dressed, a, b, v)[2] @ polar(dressed, a, b, w)[2]
            u, r, _ = polar(material, a, b, v)
            t, h, _ = polar(material, a, b, w)
            chord = np.sqrt((u - t) ** 2 + (r - h) ** 2 + 2 * r * h * (1 - np.clip(cosine, -1, 1)))
            for root in edge:
                assert (
                    chord
                    <= np.linalg.norm(material[v] - material[root])
                    + np.linalg.norm(material[w] - material[root])
                    + 1e-8
                )
            # Do not try to unfold shorter local chords in the dressed
            # configuration. It stores additional sub-triangle folds.
            chords.append(round(float(min(chord, np.linalg.norm(dressed[v] - dressed[w]))), 8))
    return chords


result = []
for side, panel in enumerate(surface["panels"]):
    assert cut[side]["ease"] == 92
    ids = np.array([lookup[i] for i in panel["native_sites"]])
    points = spread[ids]
    faces = np.array(panel["triangles"]).reshape(-1, 3)
    roots = np.flatnonzero(np.array(panel["pin_sites"]) >= 0)
    crown = cut[side]["crown"]
    if "rings" in panel:
        assert local and not poses
        ring = panel["rings"][-1]
        if len(ring) == 22:
            slots = range(7 + side, 13)
        else:
            assert len(ring) == 17
            slots = range(-3 + side, 3)
        crown = [ring[j] for j in slots]
        panel["cut"]["crown"] = crown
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
    if local:
        # A one-sided geodesic bound accelerates tension propagation to
        # the closest existing support. No new points are fixed to the arm.
        fixed = np.concatenate([roots, crown])
        dist = paths(points, faces, fixed)
        result[-1]["reach"] = [
            [int(fixed[i]), round(float(dist[i, j]), 7)] for j, i in enumerate(dist.argmin(axis=0))
        ]
        dressed = np.array(panel["rest"]) + panel["cut"]["offset"]
        # Integrate a uniform areal density. Normalizing by mean nodal area
        # keeps dimensions independent of the number of local samples.
        lumped = np.bincount(faces.ravel(), np.repeat(areas / 3.0, 3))
        assert lumped.min() > 0 and np.isclose(lumped.sum(), areas.sum())
        result[-1]["mobility"] = (lumped.mean() / lumped).round(8).tolist()
        result[-1]["hinges"] = hinge_chords(points, dressed, faces)
    # Reconstruct the measured rigid wrist transform from all sampled rim
    # points, independently of the re-cut upper arc. Do not apply slide.
    if poses:
        # Replay the unchanged #59 pose capture. Local sites are appended
        # after all original boundary IDs, never interleaved with them.
        route_stride = 125 if local else len(points)
        rim = np.flatnonzero(panel["cuff"])
        bind = np.array(panel["rest"])[rim]
        centered = bind - bind.mean(0)
        bounds = np.minimum(proxy[:, crown], fine[:, crown])
        deficits = []
        for row in poses:

            def sample(field, ids):
                return np.array([row[field][str(side * route_stride + k)] for k in ids])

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
if local:
    for panel, metric in zip(surface["panels"], result):
        panel["cut"]["metric"] = metric
    result = surface
destination.write_text(json.dumps(result, separators=(",", ":")) + "\n")
