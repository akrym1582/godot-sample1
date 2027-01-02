"""Compare material strain and outer display triangles to the same D reference."""

import argparse
import numpy as np
from inspect_transfer import records


def edges(t):
    return np.unique(np.sort(np.vstack([t[:, [i, i - 1]] for i in range(3)]), axis=1), axis=0)


def area(x, t):
    a, b, c = x[t].transpose(1, 0, 2)
    return np.linalg.norm(np.cross(b - a, c - a), axis=1) * 0.5


def measure(control, other):
    base = list(records(control + ".mesh", "f3 f4 f3 i4 f4 i3 f3 f3 i3 f1 i1 i2 f3 i8 f8 i3 i1"))
    material = base[7]
    paired = base[12][base[11].ravel()]
    _, _, shell, proxy = records(control + ".body", "i1 i3 i3 i3")
    outer = shell[(shell % 2 == 0).all(axis=1)]
    frames = [165, *range(220, 236), 255, 323]
    for prefix in [control, other]:
        mesh = list(records(prefix + ".mesh", "f3 f4 f3 i4 f4 i3 f3 f3 i3 f1 i1 i2 f3 i8 f8 i3 i1"))
        assert all(np.array_equal(base[i], mesh[i]) for i in (7, 8, 10, 11, 13, 14, 15))
        _, _, faces, tri = records(prefix + ".body", "i1 i3 i3 i3")
        assert np.array_equal(shell, faces) and np.array_equal(tri, proxy)
        samples = [list(records(prefix + ".face" + str(t), "f3 f3 f3")) for t in frames]
        for name, t, reference, col in [
            ("material", proxy, material, 2),
            ("draw vs D bind", outer, paired, 1),
        ]:
            a, b = edges(t).T
            norm = lambda x: np.linalg.norm(x[a] - x[b], axis=1)
            lengths = norm(reference)
            keep = lengths > 0.0001
            area0 = area(reference, t)
            ok = area0 > 1e-9
            ratios = np.stack([norm(s[col])[keep] for s in samples]) / lengths[keep]
            ar = np.stack([area(s[col], t)[ok] for s in samples]) / area0[ok]
            i, j = np.unravel_index(ratios.argmax(), ratios.shape)
            print(
                prefix,
                name,
                "p95/max",
                np.percentile(ratios, [95, 100]).round(3),
                "worst tick",
                frames[i],
                "mm",
                np.round(1000 * lengths[keep][j] * np.array([1, ratios[i, j]]), 2),
                "area <10%",
                int((ar < 0.1).sum()),
                "of",
                ar.size,
                "excluded edges/faces",
                (~keep).sum(),
                (~ok).sum(),
            )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("control")
    parser.add_argument("candidate")
    args = parser.parse_args()
    measure(args.control, args.candidate)
