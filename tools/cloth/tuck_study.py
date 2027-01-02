"""A folded transverse ease comparison on the exported Tailored D panel."""

import argparse
import json
import numpy as np
from pathlib import Path
from fit_cuff import SHOULDERS, ELBOWS, unit, hinge_lengths, edges_for, smooth
from scipy.optimize import minimize


def recut(p, material, worn, free, faces, a, b):
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import dijkstra

    metric = p["cut"]["metric"]
    ring = {node: k for k, row in enumerate(p["rings"]) for node in row if node >= 0}
    across = np.array([ring[i] == ring[j] for i, j in zip(a, b)])

    def lengths(x):
        return np.linalg.norm(x[a] - x[b], axis=1)

    base = lengths(material)
    # Choose transverse reserves from the two matching cloth stations.
    # Keep 8% shaping ease and discourage loss of warp/diagonal length.
    target = np.where(across, np.clip(1.08 * lengths(worn), 0.74 * base, base), base)
    weights = np.where(across, 2.0, 1.0)

    def solve(variables):
        x = material.copy()
        x[free] = variables.reshape(-1, 3)
        d = x - material
        length = lengths(x)
        loss = length - target
        short = np.minimum(length - np.where(across, target, 0.985 * base), 0.0)
        grad = 0.04 * d
        dg = ((weights * loss + 8 * short) / length)[:, None] * (x[a] - x[b])
        np.add.at(grad, a, dg)
        np.add.at(grad, b, -dg)
        return 0.5 * (0.04 * (d * d).sum() + loss @ (weights * loss) + 8 * short @ short), grad[free].ravel()

    result = minimize(solve, material[free].ravel(), jac=True, method="L-BFGS-B", options={"ftol": 1.0e-14})
    assert result.success
    x = material.copy()
    x[free] = result.x.reshape(-1, 3)
    lengths_new = lengths(x)
    print("warp/diagonal minimum", min((lengths_new / base)[~across]))
    tri = x[faces]
    cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    old = material[faces]
    assert np.all((cross * np.cross(old[:, 1] - old[:, 0], old[:, 2] - old[:, 0])).sum(1) > 0)
    area = 0.5 * np.linalg.norm(cross, axis=1)
    lumped = np.bincount(faces.ravel(), np.repeat(area / 3, 3))
    fixed = np.r_[np.flatnonzero(np.asarray(p["pin_sites"]) >= 0), p["cut"]["crown"]]
    graph = coo_matrix((lengths_new, (a, b)), shape=(len(x), len(x))).tocsr()
    paths = dijkstra(graph, directed=False, indices=fixed)
    metric.update(
        material=x.round(8).tolist(),
        area=area.round(10).tolist(),
        mobility=(lumped.mean() / lumped).round(8).tolist(),
        reach=[[int(fixed[i]), round(float(paths[i, j]), 7)] for j, i in enumerate(paths.argmin(0))],
    )
    for node, routes in metric["routes"]:
        for pair in routes:
            pair[1] = min(pair[1], round(float(paths[list(fixed).index(pair[0]), node]), 7))
    return x


def pattern(p, side, take, trim, guard, elbow_ease=False):
    c = p["cut"]
    metric = c["metric"]
    material = np.array(metric["material"])
    rest = np.array(p["rest"])
    worn = rest + c["offset"]
    faces = np.array(p["triangles"]).reshape(-1, 3)
    a, b = edges_for(faces).T
    # Cut stays intact. Build the fold's closed-state chord and dihedral
    # guides separately from its fully extended material length and area.
    shoulder = SHOULDERS[side]
    axis = unit(ELBOWS[side] - shoulder)
    z = (worn - shoulder) @ axis
    radial = worn - shoulder - np.outer(z, axis)
    r = np.linalg.norm(radial, axis=1)
    mask = np.zeros(len(worn))
    for row, factor in zip(p["rings"][1:7], [0.4, 0.83, 1, 1, 0.7, 0.25]):
        for j in range(5, 16):
            i = row[j]
            if i >= 0 and p["pin_sites"][i] < 0 and not p["cuff"][i]:
                mask[i] = factor * smooth(0.045, 0.08, r[i]) * (1 - smooth(0.12, 0.185, r[i]))
    if elbow_ease and side == 0:
        # Restore room on the inside of the fold adjacent to the right
        # forearm. Keep shoulder, rear pouch and cuff stations unchanged.
        for station, factor in ((2, 0.85), (3, 0.45), (4, 0.65), (5, 0.85)):
            for column in (5, 6, 8, 10):
                i = p["rings"][station][column]
                if i >= 0:
                    mask[i] *= factor
    ideal = worn - radial * (mask * take / np.maximum(r, 0.05))[:, None]

    def lengths(x):
        return np.linalg.norm(x[a] - x[b], axis=1)

    base = lengths(worn)
    limit = np.maximum(base, lengths(material))
    free = mask > 0

    def normals(x):
        u, v, w = x[faces].transpose(1, 0, 2)
        return np.cross(v - u, w - u)

    def solve(variables):
        x = worn.copy()
        x[free] = variables.reshape(-1, 3)
        d = x - ideal
        length = lengths(x)
        # Avoid new tension, keep folded edge reserve near seams.
        hi = np.maximum(length - limit, 0.0)
        lo = np.minimum(length - 0.65 * base, 0.0)
        grad = d.copy()
        dg = ((14 * hi + 6 * lo) / length)[:, None] * (x[a] - x[b])
        np.add.at(grad, a, dg)
        np.add.at(grad, b, -dg)
        return 0.5 * ((d * d).sum() + 14 * hi @ hi + 6 * lo @ lo), grad[free].ravel()

    result = minimize(solve, worn[free].ravel(), jac=True, method="L-BFGS-B", options={"ftol": 1e-14})
    assert result.success
    out = worn.copy()
    out[free] = result.x.reshape(-1, 3)
    shift = out - worn
    # Where neighboring rails change direction sharply, taper the take
    # locally until the two reference frames keep a positive projected area.
    if guard:
        for _ in range(32):
            bad = np.zeros(len(faces), dtype=bool)
            for origin in [rest, worn]:
                n = normals(origin)
                bad |= (n * normals(origin + shift)).sum(1) < 0.32 * (n * n).sum(1)
            if not bad.any():
                break
            shift[np.unique(faces[bad])] *= 0.85
        else:
            raise ValueError("fold reverses a reference face")
        out = worn + shift
    p["rest"] = (rest + shift).round(8).tolist()
    if trim:
        material = recut(p, material, out, free, faces, a, b)
    metric["hinges"] = list(hinge_lengths(material, out, faces))
    # Paired contact distances are relative to the same worn shape.
    for edge in p["separation"]:
        i, j = edge[:2]
        change = np.linalg.norm(out[i] - out[j]) - np.linalg.norm(worn[i] - worn[j])
        edge[2] = round(max(0.001, edge[2] + change), 8)
    print(
        side,
        "mobile",
        free.sum(),
        "new stretch mm",
        1000 * max(lengths(out) - limit),
        "peak shift mm",
        1000 * np.linalg.norm(shift, axis=1).max(),
    )
    for row in p["rings"][1:6]:
        ids = [i for i in row[5:16] if i >= 0]
        print(
            "material / original / folded mm",
            *[
                round(1000 * np.linalg.norm(np.diff(v[ids], axis=0), axis=1).sum())
                for v in (material, worn, out)
            ],
        )


def pair_offsets(data, delta):
    # Match the deployed far overrides before summing weights. Apply the
    # same bind-space shift to the lining as to the outer layer.
    far = {edit[0]: edit[3] for edit in data["far_rebind"]}
    for lod in ["near", "far"]:
        values = data["panels"][0]["cut"][lod]
        assert len(values) == len(data[lod])
        for i, entry in enumerate(data[lod]):
            if lod == "far" and i in far:
                entry = data["near"][far[i]]
            weights = np.array(entry[10:18]) / 65535.0
            assert abs(weights.sum() - 1) < 0.0001
            shift = weights @ delta[entry[2:10]]
            values[i] = (np.asarray(values[i]) + np.rint(shift * 1e5).astype(int)).tolist()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("take_mm", type=float)
    parser.add_argument("--trim", action="store_true")
    parser.add_argument("--guard", action="store_true")
    parser.add_argument("--pair", action="store_true")
    parser.add_argument("--elbow-ease", action="store_true")
    args = parser.parse_args()
    assert args.source.resolve() != args.output.resolve() and 0 < args.take_mm <= 30
    data = json.loads(args.source.read_text())
    original = np.vstack([p["rest"] for p in data["panels"]])
    for side, panel in enumerate(data["panels"]):
        pattern(panel, side, args.take_mm / 1000, args.trim, args.guard, args.elbow_ease)
    if args.pair:
        pair_offsets(data, np.vstack([p["rest"] for p in data["panels"]]) - original)
    args.output.write_text(json.dumps(data, separators=(",", ":")) + "\n")
