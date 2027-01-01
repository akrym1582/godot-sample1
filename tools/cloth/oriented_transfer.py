"""Resolve far-to-near ambiguities before fitting the two layers of the pocket.

Run from the project root with the paired sleeve bake directory and destination.
Uses unthickened Blender geometry and the original near control IDs only.
"""

import json
from pathlib import Path
import sys

import numpy as np
from scipy.spatial import cKDTree


def normals(points, faces):
    a, b, c = points[faces].transpose(1, 0, 2)
    normal = np.cross(b - a, c - a)
    sums = np.zeros_like(points)
    for col in faces.T:
        np.add.at(sums, col, normal)
    return sums / np.maximum(np.linalg.norm(sums, axis=1, keepdims=True), 1.0e-12)


def remap(work):
    data = json.loads(Path("art/cloth/pocket.json").read_text())

    def surface(lod):
        pattern = np.load(work / f"pattern-{lod}.npz")
        ids = {int(k): i for i, k in enumerate(np.load(work / f"{lod}-shell.npy"))}
        ix = [ids[r[0]] for r in data[lod]]
        return pattern["points"][ix], normals(pattern["points"], pattern["faces"])[ix]

    near, n0 = surface("near")
    far, n1 = surface("far")
    changes = []
    for side in range(2):
        src = np.flatnonzero(np.array([r[2] // 165 for r in data["near"]]) == side)
        dst = np.flatnonzero(np.array([r[2] // 165 for r in data["far"]]) == side)
        dist, ix = cKDTree(near[src]).query(far[dst], k=16)
        # Only reconsider a binding when the nearest point faces away.
        # A competing sample must lie within one local cell of the closest.
        candidates = src[ix]
        agreement = (n0[candidates] * n1[dst, None]).sum(axis=2)
        score = dist + 0.014 * (1 - agreement)
        for j, best in enumerate(score.argmin(axis=1)):
            if best == 0 or agreement[j, 0] >= 0.25 or agreement[j, best] < 0.5:
                continue
            i = int(dst[j])
            k = int(candidates[j, best])
            old = data["far"][i]
            new = data["near"][k]
            assert old[2:] == data["near"][int(candidates[j, 0])][2:]
            assert sum(new[10:]) == 65535 and all(
                u // 165 == side for u, w in zip(new[2:10], new[10:]) if w
            )
            changes.append([i, *old[:2], k])
    return sorted(changes)


if __name__ == "__main__":
    result = remap(Path(sys.argv[1]))
    print("Rebound far pairs", len(result))
    Path(sys.argv[2]).write_text(json.dumps(result, separators=(",", ":")) + "\n")
