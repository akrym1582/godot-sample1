"""Blender: -P tools/cloth/face_contacts.py -- PREFIX

Use the --face-audit replay. Count distinct cloth triangles intersecting
the posed skin. Omit skin triangles straddling two labels. This captures
intersections, not their depth, visibility or the open cuff silhouette.
"""
import sys
from pathlib import Path

import numpy as np
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from inspect_transfer import records


def tree(vertices, faces):
    assert np.isfinite(vertices).all()
    return BVHTree.FromPolygons(vertices.tolist(), faces.tolist(), all_triangles=True)


def audit(prefix):
    labels, body, shell, proxy = records(str(prefix) + ".body", "i1 i3 i3 i3")
    # Even slots of the paired draw stream are the outer layer.
    outer = shell[(shell % 2 == 0).all(axis=1)]
    regions = [body[(labels.ravel()[body] == group).all(axis=1)] for group in (1, 2)]
    assert len(outer) and all(map(len, regions)) and len(proxy) == 600
    samples = [p for p in prefix.parent.glob(prefix.name + ".face*") if p.suffix[5:].isdigit()]
    assert samples
    print("tick,forearm_proxy,forearm_outer,hand_proxy,hand_outer")
    for sample in sorted(samples, key=lambda p: int(p.suffix[5:])):
        skin, garment, points = records(sample, "f3 f3 f3")
        assert len(points) == 330 and len(skin) == len(labels)
        surfaces = [tree(points, proxy), tree(garment, outer)]
        counts = []
        for triangles in regions:
            tissue = tree(skin, triangles)
            for surface in surfaces:
                counts.append(len({a for a, _ in surface.overlap(tissue)}))
        print(sample.suffix[5:], *counts, sep=",")


if __name__ == "__main__":
    audit(Path(sys.argv[-1]))
