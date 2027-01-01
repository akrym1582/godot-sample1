"""Fit the spread-cut metric back to the standing material surface."""

from pathlib import Path
import json
import sys
import numpy as np
from scipy.sparse import coo_matrix, diags
from scipy.sparse.linalg import factorized
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

work = Path(sys.argv[1])
output = Path(sys.argv[2])
result = json.loads(output.read_text())
ease = result[0]["ease"]
material = np.load(work / f"spread-{ease}.npy")
original = np.load(work / "spread-0.npy")
near = np.load(work / "pattern-near.npz")
far = np.load(work / "pattern-far.npz")
faces = near["faces"]
sites = np.load(work / "near-shell.npy")
draw = np.array(json.loads((work / "render-near.json").read_text()))
surface = json.loads(Path("avatar/cloth/traveler-continuous-study.json").read_text())
paired = {outer: inner for outer, inner, *_ in surface["near"]}
p = near["points"].copy()
mask = np.array([i in paired for i in sites])
p[mask] = (draw[sites[mask]] + draw[[paired[i] for i in sites[mask]]]) * 0.5
edges = np.unique(np.sort(np.concatenate([faces[:, [i, i - 1]] for i in range(3)]), axis=1), axis=0)
a, b = edges.T
n = len(p)
incidence = coo_matrix(
    (np.tile([1.0, -1.0], len(a)), (np.repeat(np.arange(len(a)), 2), edges.ravel())), shape=(len(a), n)
).tocsr()
length = lambda v: np.linalg.norm(v, axis=1)
target = length(incidence @ p) * length(incidence @ material) / length(incidence @ original)
lap = incidence.T @ incidence
# Preserve the sewing plane, keep the mouth open, give the elbow and bottom
# room to fold. The Laplacian term discourages high-frequency corrugations.
frozen = (~mask) | (abs(original[:, 0]) < 0.146)
pins = np.where(frozen, 1e5, np.where(near["mask"][2:4].any(0), 0.012, 0.00024))
# Keep the two ends of sub-2 mm detail edges moving together.
short = incidence[length(incidence @ p) < 0.002]
stability = diags(pins) + 0.16 * (lap.T @ lap) + 12 * (short.T @ short)
solve = factorized((lap + stability).tocsc())
bias = stability @ p
q = p.copy()
for _ in range(36):
    delta = incidence @ (0.50 * q + 0.50 * p)
    q = solve(bias + incidence.T @ (delta * (target / np.maximum(1e-8, length(delta)))[:, None]))
q[frozen] = p[frozen]
offset = q - p
np.save(work / "fitted.npy", q)
print("fit displacement mm", np.percentile(length(offset[mask]) * 1000, [0, 50, 95, 100]))
print(
    "edge / target",
    np.percentile((length(incidence @ q) / target)[mask[a] & mask[b]], [0, 5, 50, 95, 100]),
)


def normals(vertices):
    vec = np.cross(
        vertices[faces[:, 1]] - vertices[faces[:, 0]], vertices[faces[:, 2]] - vertices[faces[:, 0]]
    )
    result = np.zeros_like(vertices)
    for j in faces.T:
        np.add.at(result, j, vec)
    return result / np.maximum(1.0e-9, length(result))[:, None]


def face_normals(vertices):
    return np.cross(
        vertices[faces[:, 1]] - vertices[faces[:, 0]], vertices[faces[:, 2]] - vertices[faces[:, 0]]
    )


print("opposing vertex normals", np.sum(np.sum(normals(q) * normals(p), axis=1) < 0))
print("opposing faces", np.sum(np.sum(face_normals(q) * face_normals(p), axis=1) < 0))
lookup = {int(vertex): i for i, vertex in enumerate(sites)}
for side, panel in enumerate(surface["panels"]):
    ids = [lookup[i] for i in panel["native_sites"]]
    # Fit motion limits against the standing mesh too. A loose spread cut
    # cannot guarantee slack after easing the sleeve onto the arm.
    roots = np.flatnonzero(np.array(panel["pin_sites"]) >= 0)
    tri = np.array(panel["triangles"]).reshape(-1, 3)
    proxy = np.unique(np.sort(np.concatenate([tri[:, [i, i - 1]] for i in range(3)]), axis=1), axis=0)
    u, v = proxy.T
    distance = length(q[np.array(ids)[u]] - q[np.array(ids)[v]])
    graph = coo_matrix((distance, proxy.T), shape=(len(ids), len(ids))).tocsr()
    routes = dijkstra(graph, directed=False, indices=roots)
    paths = coo_matrix((length(incidence @ q), edges.T), shape=(n, n)).tocsr()
    fine = dijkstra(paths, directed=False, indices=np.array(ids)[roots])[:, ids]
    result[side]["reach"] = [
        [int(roots[i]), round(float(routes[i, j]), 7)] for j, i in enumerate(routes.argmin(axis=0))
    ]
    result[side]["routes"] = [
        [int(j), [[int(k), round(float(min(routes[i, j], fine[i, j])), 7)] for i, k in enumerate(roots)]]
        for j in result[side]["crown"]
    ]
    result[side]["heights"] = original[ids, 1].round(6).tolist()
    result[side]["offset"] = offset[ids].round(7).tolist()
for name, source in [("near", near), ("far", far)]:
    local = np.load(work / f"{name}-shell.npy")
    inverse = {int(v): i for i, v in enumerate(local)}
    if name == "near":
        delta = offset
    else:
        distance, index = cKDTree(near["points"]).query(far["points"], k=4)
        w = 1 / np.maximum(distance, 0.00001) ** 2
        delta = np.sum(offset[index] * w[:, :, None], axis=1) / w.sum(1)[:, None]
    result[0][name] = (
        np.rint(np.array([delta[inverse[v]] for v, *_ in surface[name]]) * 100000).astype(int).tolist()
    )
output.write_text(json.dumps(result, separators=(",", ":")) + "\n")
