"""Blender diagnostic for paired 60 Hz cloth_transfer.gd --coverage --run-coverage.

Cast missed forearm rays at a virtual fan over the sleeve opening. Separately
check for cloth just inside the skin. These counts can overlap. The virtual
cap never enters the simulator or the display, and a folded or concave rim
can bias the fan. Neither test measures on-screen visibility.
"""

import sys
from collections import Counter
from pathlib import Path

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from inspect_transfer import records

prefix = sys.argv[-1]
ids, groups, faces = records(prefix + ".arm", "i1 i1 i3")
forearm = np.flatnonzero((groups[:, 0] == 1) | (groups[:, 0] == 3))
# Pair members are consecutive in the coverage stream. Use only the outer
# sheet to identify its two sleeve vents and two sleeve openings.
counts = Counter(
    tuple(sorted((int(a), int(b))))
    for t in faces[(faces % 2 == 0).all(1)]
    for a, b in zip(t, np.roll(t, 1))
)
links = {k for k, n in counts.items() if n == 1}
loops = []
while links:
    a, b = min(links)
    links.remove((a, b))
    loop = [a, b]
    while loop[-1] != loop[0]:
        options = [edge for edge in links if loop[-1] in edge]
        assert len(options) == 1
        pair = options[0]
        links.remove(pair)
        loop.append(sum(pair) - loop[-1])
    loops.append(loop)
mesh = list(
    records(prefix + ".mesh", "f3 f4 f3 i4 f4 i3 f3 f3 i3 f1 i1 i2 f3 i8 f8 i3 i1")
)
pairs, blouse = mesh[11:13]
cuffs = []
for loop in loops:
    center = blouse[pairs[np.array(loop[:-1]) // 2, 0]].mean(axis=0)
    if abs(center[0]) > 0.23 and center[1] > 0.78:
        cuffs.append(loop)
assert len(loops) == 4 and len(cuffs) == 2
print("cuff sizes", [len(loop) - 1 for loop in cuffs])
print("MISS tick uncovered virtual-cap inward-15mm")
for tick in [165, 191, 221, 228, 230, 231, 232, 233]:
    skin, n, shell = records(prefix + ".arm" + str(tick), "f3 f3 f3")
    tree = BVHTree.FromPolygons(shell.tolist(), faces.tolist(), all_triangles=True)
    cap = []
    for loop in cuffs:
        center = shell[loop[:-1]].mean(0)
        cap.extend([[center, shell[i], shell[j]] for i, j in zip(loop, loop[1:])])
    virtual = BVHTree.FromPolygons(
        np.array(cap).reshape(-1, 3).tolist(),
        np.arange(3 * len(cap)).reshape(-1, 3).tolist(),
        all_triangles=True,
    )
    hits = np.zeros(3, dtype=int)
    for i in forearm:
        x = Vector(skin[i])
        normal = Vector(n[i])
        if tree.ray_cast(x, normal, 0.20)[0] is not None:
            continue
        hits += [
            1,
            virtual.ray_cast(x, normal, 0.2)[0] is not None,
            tree.ray_cast(x, -normal, 0.015)[0] is not None,
        ]
    print("MISS", tick, *hits)
