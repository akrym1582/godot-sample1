"""Measure the sewn front outline, joint fit and pattern agreement in mm."""
import json
from pathlib import Path
import sys

from mathutils.bvhtree import BVHTree
import numpy as np


def outline(points, edges, samples, sign):
    a, b = points[edges[:, 0]], points[edges[:, 1]]
    low, high = np.minimum(a[:, 2], b[:, 2]), np.maximum(a[:, 2], b[:, 2])
    result = []
    for height in samples:
        crossing = (low <= height) & (height < high)
        first, second = a[crossing], b[crossing]
        weight = (height-first[:, 2])/(second[:, 2]-first[:, 2])
        side = sign*(first[:, 0]+weight*(second[:, 0]-first[:, 0]))
        result.append(float(np.max(side[side > 0])) if np.any(side > 0) else None)
    return result


def triangle_edges(faces):
    return np.unique(np.sort(np.vstack((faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]])),
                             axis=1), axis=0)


def face_triangles(pattern, piece):
    indices = np.asarray(pattern["bind"])
    result = []
    for q in pattern["faces"]:
        if pattern["names"][q[0]] != piece:
            continue
        result.append(indices[q[:3]])
        if len(q) == 4:
            result.append(indices[[q[0], q[2], q[3]]])
    return np.asarray(result)


def surface(points, tris):
    return BVHTree.FromPolygons(points.tolist(), tris.tolist(), all_triangles=True)


def main():
    out = Path(sys.argv[-1])
    names = ["reference", "cut"]
    patterns = {name: json.loads((out/name/"pattern.json").read_text()) for name in names}
    fitted = {name: np.load(out/name/"fits-crown.npz") for name in names}
    form = np.load(out/"reference"/"form.npz")
    p, q = (patterns[name] for name in names)
    assert p["bind"] == q["bind"] and p["faces"] == q["faces"]
    markers = {m["name"]: m["ids"] for m in p["marks"]}
    for label in ("Sodetsuke", "CuffBelow"):
        seams = [{s["name"]: s for s in c["seams"]} for c in (p, q)]
        for side in "LR":
            a, b = (groups[label+side] for groups in seams)
            assert a == b
            assert np.array_equal(np.asarray(p["mm"])[a["a"]], np.asarray(q["mm"])[b["a"]])

    profiles = {}
    form_edges = triangle_edges(form["tri"])
    for frame in (1, 169, 1081, 1177):
        body = form[f"v{frame}"] * 1000
        body_bvh = surface(body, form["tri"])
        joints = dict(zip(form["names"], form[f"bones{frame}"] * 1000))
        profiles[frame] = {}
        for side, sign in (("L", 1), ("R", -1)):
            tris = face_triangles(p, "Sode"+side)
            edges = triangle_edges(tris)
            fold = np.asarray(p["bind"])[markers["Sodeyama"+side]]
            arm = np.array([joints[bone+side] for bone in ("Arm", "Elbow", "Hand")])
            # Restrict the arm overlay to the same shoulder-to-wrist height band.
            heights = np.linspace(arm[:, 2].min()+9, arm[:, 2].max()-9, 91)
            profiles[frame][side] = {"z_mm": heights.tolist(),
                                     "body": outline(body, form_edges, heights, sign)}
            for name in names:
                fit = fitted[name][f"fit{frame}"]
                hits = surface(fit, tris).overlap(body_bvh)
                edge_data = fitted[name]["edges"]
                vertices = np.asarray(patterns[name]["grid"], dtype=object)[edge_data[:, 4:6].astype(int)]
                sleeve = np.all(vertices[:, :, 0] == "Sode"+side, axis=1)
                cols = vertices[:, :, 1].astype(int)
                rows = abs(vertices[:, :, 2].astype(int))
                bend_diag = sleeve & (cols.min(axis=1) >= 1) & (cols.max(axis=1) <= 5)
                bend_diag &= (rows.max(axis=1) <= 4) & (cols[:, 0] != cols[:, 1]) & (rows[:, 0] != rows[:, 1])
                links = edge_data[bend_diag]
                lengths = np.linalg.norm(fit[links[:, 0].astype(int)]-fit[links[:, 1].astype(int)], axis=1)
                strain = lengths / links[:, 2]
                result = profiles[frame][side]
                result[name] = outline(fit, edges, heights, sign)
                progress = np.linalg.norm(np.diff(fit[fold], axis=0), axis=1).sum()
                print("POSE", frame, side, name, "fold_mm", round(progress, 2),
                      "elbow_diagonals", len(links), "diag_p95", round(float(np.percentile(strain, 95)), 3),
                      "diag_max", round(float(strain.max()), 3),
                      "body_intersecting_sleeve_faces", len({i for i, _ in hits}), "of", len(tris))
            if frame == 1:
                diffs = np.array(profiles[frame][side]["reference"], dtype=float) - np.array(
                    profiles[frame][side]["cut"], dtype=float)
                print("OUTLINE", side, "inward median mm shoulder/elbow/forearm",
                      [round(float(np.nanmedian(block)), 2) for block in np.array_split(diffs[::-1], 3)])
    (out/"profiles.json").write_text(json.dumps(profiles, indent=2))


if __name__ == "__main__":
    main()
