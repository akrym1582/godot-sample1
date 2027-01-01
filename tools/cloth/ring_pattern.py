"""A single folded sleeve. Rings run around the arm and hanging pocket.
Only the terminal ring is sewn shut below the wrist opening.
"""

from collections import Counter
import numpy as np
from scipy.sparse.csgraph import connected_components, dijkstra


def rings(faces, points, cloth, pin, mouth, graph, side, pocket):
    x = cloth.copy()
    x[:, 0] = abs(x[:, 0])
    edge_count = Counter(tuple(sorted(e)) for t in faces for e in zip(t, np.roll(t, 1)))
    boundary = np.unique([e for e, k in edge_count.items() if k == 1])
    root = np.zeros(len(x), bool)
    root[boundary] = True
    root[mouth] = False
    assert pin[root].sum() == pin.sum()

    def pick(mask, target):
        return np.argmin(np.linalg.norm(x - target, axis=1) + 100 * (~mask))

    g = graph(faces, x)

    def path(start, end, axis, level):
        w = g.copy().tocoo()
        w.data *= 1 + 80 * abs(x[w.row, axis] - level)
        _, prev = dijkstra(
            w.tocsr(), indices=start, directed=False, return_predecessors=True
        )
        ids = [end]
        while ids[-1] != start:
            ids.append(prev[ids[-1]])
            assert ids[-1] >= 0
        return ids[::-1]

    top = path(
        pick(pin, [0.125, 1.456, 0.003]), pick(mouth, [0.704, 1.456, 0.014]), 1, 1.456
    )
    corner = pick(~(mouth | root), [0.669, 0.907, 0])
    hem = path(pick(root, [0.225, 0.873, 0]), corner, 1, 0.878)
    lower = path(corner, pick(mouth, [0.7, 1.25, 0.012]), 0, 0.692)
    inside = np.ones(len(x), bool)
    inside[top + hem + lower] = False
    _, labels = connected_components(graph(faces, x, inside), directed=False)
    regions = np.argsort(np.bincount(labels))[-2:]
    regions = sorted(regions, key=lambda l: x[labels == l, 2].mean(), reverse=True)
    assert min(sum(labels == k) for k in regions) > len(x) * 0.32

    def distance(ids):
        return dijkstra(g, indices=ids, directed=False, min_only=True)

    left = distance(np.where(root)[0])
    right = distance(np.r_[np.where(mouth)[0], lower])
    up = distance(top)
    down = distance(hem)
    uv = np.stack([left / (left + right), up / (up + down)], axis=1)
    assert np.isfinite(uv).all()

    def resample(ids, count):
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(x[ids], axis=0), axis=1))]
        return np.array(ids)[abs(s[:, None] - np.linspace(0, s[-1], count)).argmin(0)]

    if pocket:
        # 7 rings of 18 and 2 of 22. Close only the last five sites of the
        # final ring below the hand. Sample four extra arcs at the wrist.
        crown = resample(top, 9)
        floor = resample(hem, 9)
        seam = resample(lower, 6)
        grid = np.full((9, 22), -1)
        steps = list(range(-8, 10))
        full = sorted(steps + [-1.5, -0.5, 0.5, 1.5])

        def slot(j):
            return full.index(j)

        grid[:, slot(0)] = crown
        grid[:, slot(9)] = floor
        for h in range(4, 9):
            grid[-1, slot(h)] = grid[-1, slot(-h)] = seam[9 - h]
        for i in range(9):
            for j in steps if i < 7 else full:
                r = slot(j)
                if grid[i, r] >= 0:
                    continue
                mask = labels == regions[int(j < 0)]
                h = abs(j)
                if i == 0:
                    mask &= root & (pin == (h <= 4 - int(side == 1 and j > 0)))
                elif i == 8:
                    mask &= mouth
                else:
                    mask &= ~(root | mouth)
                mask[grid[grid >= 0]] = False
                assert mask.any()
                v = h / 9
                if i == 8:
                    v = 0.38 * h / 4
                grid[i, r] = np.argmin(
                    np.linalg.norm(uv - [i / 8, v], axis=1) + 100 * (~mask)
                )
        ids = np.unique(grid[grid >= 0])
        assert len(ids) == 165, len(ids)
        grid[grid >= 0] = np.searchsorted(ids, grid[grid >= 0])
        tri = []
        for i in range(8):
            row = steps if i < 7 else full
            for q, j in enumerate(row):
                prev = row[q - 1]
                a, b, c, d = (
                    grid[i, slot(prev)],
                    grid[i + 1, slot(prev)],
                    grid[i + 1, slot(j)],
                    grid[i, slot(j)],
                )
                if i == 6 and -2 < j <= 2:
                    mid = grid[i + 1, slot(j - 0.5)]
                    tri.extend([[a, b, mid], [a, mid, d], [d, mid, c]])
                else:
                    tri.extend(
                        [[a, b, c], [a, c, d]]
                        if (i + q) % 2 or i == 7
                        else [[a, b, d], [b, c, d]]
                    )
    else:
        crown = resample(top, 10)
        floor = resample(hem, 10)
        seam = resample(lower, 6)
        # One loop of 17, shared sleeve mountain and bottom. At column 9
        # the downward and upward traversals of the lower seam are identical.
        grid = np.full((10, 17), -1)
        grid[:, 0] = crown
        grid[:, 8] = floor
        grid[9, 4:9] = seam[-2::-1]
        grid[9, 9:14] = seam[1:]
        grid[9, 3] = seam[-1]
        for j, k in enumerate(regions):
            for i in range(10):
                for h in range(1, 8 + j):
                    r = h if not j else -h
                    if grid[i, r] >= 0:
                        continue
                    mask = labels == k
                    if i == 0:
                        mask &= root & (pin == (h <= 4 - int(side == 1 and j == 0)))
                    elif i == 9:
                        mask &= mouth
                    else:
                        mask &= ~(root | mouth)
                    mask[grid[grid >= 0]] = False
                    assert mask.any()
                    v = h / (8 + j)
                    if i == 9:
                        v = 0.38 * h / (3 + j)
                    grid[i, r] = np.argmin(
                        np.linalg.norm(uv - [i / 9, v], axis=1) + 100 * (~mask)
                    )
        ids, rev = np.unique(grid.ravel(), return_inverse=True)
        assert len(ids) == 165, len(ids)
        grid = rev.reshape(grid.shape)
        tri = []
        for i in range(9):
            for j in range(17):
                a, b, c, d = (
                    grid[i, j - 1],
                    grid[i + 1, j - 1],
                    grid[i + 1, j],
                    grid[i, j],
                )
                tri.extend(
                    [[a, b, c], [a, c, d]]
                    if (i + j) % 2 or i == 8
                    else [[a, b, d], [b, c, d]]
                )

    tri = np.array(tri)
    # Orient triangle normals against the broad +Z side of each sleeve.
    t = cloth[ids[tri]]
    if np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[22 if pocket else 10, 2] < 0:
        tri = tri[:, ::-1]
    # Every interior edge has one return edge. Exactly two open loops remain.
    directed = Counter((a, b) for t in tri for a, b in zip(t, np.roll(t, 1)))
    assert max(directed.values()) == 1
    boundary = {(a, b) for a, b in directed if (b, a) not in directed}
    assert len(boundary) == (30 if pocket else 24)
    assert all(
        (a in grid[0] and b in grid[0]) or (a in grid[-1] and b in grid[-1])
        for a, b in boundary
    )
    assert set(ids[grid[-1][grid[-1] >= 0]]) & set(np.where(mouth)[0]) == set(
        ids[mouth[ids]]
    )
    assert pin[ids].sum() == 9 - side and mouth[ids].sum() == (12 if pocket else 7)
    owner = dijkstra(graph(faces, points), directed=False, indices=ids).argmin(0)
    return ids, tri, owner, grid
