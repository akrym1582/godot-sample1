"""Match the spread pattern to the established 250 anchors and measure support routes."""

import argparse
import json
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

parser = argparse.ArgumentParser()
parser.add_argument("work", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--trace", type=Path)
parser.add_argument(
    "--check-fit",
    action="store_true",
    help="measure fitted.npy after the fit, without overwriting the binding",
)
parser.add_argument("--ease", type=int, choices=(0, 55, 92), default=92)
args = parser.parse_args()
data = np.load(args.work / "pattern-near.npz")
surface = json.loads(Path("avatar/cloth/traveler-continuous-study.json").read_text())
# Use shell IDs from the established binding.
# The rounded bottom differs from the source. Recover the exact ID permutation
# recorded at binding time rather than guessing by nearest point across a fold.
indices = np.load(args.work / "near-shell.npy")
spread = np.load(args.work / f"spread-{args.ease}.npy")
assert spread.shape == data["points"].shape
assert len(indices) == len(spread) and len(set(indices)) == len(spread)
lookup = {int(number): i for i, number in enumerate(indices)}
result = []
if args.trace:
    rows = [json.loads(line) for line in args.trace.read_text().splitlines()]


def paths(p, faces, start, end):
    edges = np.unique(np.sort(np.concatenate([faces[:, [i, i - 1]] for i in range(3)]), axis=1), axis=0)
    length = np.linalg.norm(p[edges[:, 0]] - p[edges[:, 1]], axis=1)
    graph = coo_matrix((length, edges.T), shape=(len(p), len(p))).tocsr()
    return dijkstra(graph, directed=False, indices=start)[:, end].T


for side, panel in enumerate(surface["panels"]):
    ids = np.array([lookup[i] for i in panel["native_sites"]])
    points = spread[ids]
    seam = np.flatnonzero(np.array(panel["pin_sites"]) >= 0)
    rim = np.flatnonzero(panel["cuff"])
    assert data["mask"][2 + side, ids[rim]].all()
    # Above the wrist only. The lower lip is a moving part of the bag.
    top = points[rim, 1] > 1.380
    assert 3 <= sum(top) < len(rim)
    result.append(dict(crown=rim[top].tolist(), ease=args.ease))
    if not args.trace:
        continue
    actual = np.load(args.work / "fitted.npy") if args.check_fit else spread
    points = actual[ids]
    fine = paths(actual, data["faces"], ids[seam], ids[rim])
    proxy = paths(points, np.array(panel["triangles"]).reshape(-1, 3), seam, rim)
    values = []
    for row in rows:
        a = np.array([row["pin"][str(i + len(points) * side)] for i in seam])
        b = np.array([row["open"][str(i + len(points) * side)] for i in rim])
        elbow = np.array(row["limb"][side][1])
        axis = np.array(row["axis"][side])
        radial = (a - elbow) - np.outer((a - elbow) @ axis, axis)
        via = elbow + 0.066 * radial / np.maximum(np.linalg.norm(radial, axis=1)[:, None], 1.0e-6)
        direct = np.linalg.norm(b[:, None] - a, axis=-1)
        path = np.linalg.norm(via - a, axis=-1) + np.linalg.norm(b[:, None] - via, axis=-1)
        values.append(
            [row["tick"], (direct - fine).max(), (path - fine)[top].max(), (path - proxy)[top].max()]
        )
    v = np.array(values)
    print(side, "phase / full rim direct, upper via elbow, upper reduced via elbow (mm deficit)")
    for lo, hi in [(0, 15), (15, 102), (160, 228), (228, 250), (250, 311)]:
        print(lo, np.round(v[(v[:, 0] >= lo) & (v[:, 0] < hi), 1:].max(0) * 1000, 1))
if not args.check_fit:
    args.output.write_text(json.dumps(result, separators=(",", ":")) + "\n")
