"""Bind paired draw vertices to a reduced cloth mesh. Requires NumPy and SciPy."""
from collections import Counter
from pathlib import Path
import argparse, json
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra
from scipy.spatial import cKDTree
arg = argparse.ArgumentParser()
arg.add_argument('source', type=Path)
arg.add_argument('destination', type=Path)
arg.add_argument('--nodes', type=int, default=125)
arg.add_argument('--folds', action='store_true', help='add local free sites for the spread cut')
arg.add_argument('--rings', choices=['uniform','pocket'], help='folded ring grid with optional cuff refinement')
opts = arg.parse_args()
if opts.rings:
    assert opts.folds
    from ring_pattern import rings
if opts.folds:
    assert opts.nodes == 125
    spread = np.load(opts.source / 'spread-92.npy')
    fitted = np.load(opts.source / 'fitted.npy')
    baseline = json.loads(Path('avatar/cloth/traveler-continuous-study.json').read_text())
    cut = json.loads(Path('art/cloth/spread-cut.json').read_text())

work = opts.source
data = {name: np.load(work / f'pattern-{name}.npz') for name in ['near', 'far']}
original = np.load(work / 'source.npy')

def ss(lo, hi, v):
    u = np.clip((v - lo) / (hi - lo), 0, 1)
    return u * u * (3 - 2 * u)

def rounded(p):
    p = p.copy()
    x, y, z = p.T
    side = x < 0
    taper = ss(0, 0.27, 0.81 - y)
    r0 = np.where(side, -0.225 + 0.073 * taper, -0.068 + 0.12 * taper)
    width = np.where(side, 0.232 - 0.174 * taper, 0.235 - 0.171 * taper)
    u = np.clip((z - r0) / width, 0, 1)
    depth = 1.022 - 0.156 * u - y
    opening = np.where(side, 0.029 * ss(0.57, 0.9, u), 0.017 * u)
    free = ss(0.01 + opening, 0.136 + opening * 0.71, depth) * ss(0.135, 0.187, np.abs(x))
    wrists = np.array([[0.284681, 0.96218, 0.147732], [-0.299848, 0.94814, -0.004055]])
    axes = np.array([[0.193199, 1.188759, 0.047627], [-0.202554, 1.191456, -0.036595]]) - wrists
    axes /= np.linalg.norm(axes, axis=1)[:, None]
    rel = p - wrists[side.astype(int)]
    axis = axes[side.astype(int)]
    axial = (rel * axis).sum(1)
    radius = np.linalg.norm(rel - axial[:, None] * axis, axis=1)
    mouth = (1 - ss(0.036, 0.101, np.abs(axial))) * (1 - ss(0.074, 0.117, radius))
    free = np.where(free > 0, np.maximum(free, ss(0.03, 0.1, depth) * ss(0.138, 0.198, np.abs(x)) * (1 - mouth)), 0)
    w = ss(0.72, 0.98, free) * (1 - ss(0.59, 0.82, y))
    z += (z - r0 - width * 0.5) * 0.54 * w
    y += 0.012 * w * (1 - ss(0.52, 0.69, y))
    return p

def graph(f, p, filter=None):
    edges = np.unique(np.sort(np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1), axis=0)
    if filter is not None:
        edges = edges[filter[edges].all(1)]
    ds = np.linalg.norm(p[edges[:, 0]] - p[edges[:, 1]], axis=1)
    return coo_matrix((ds, edges.T), shape=(len(p), len(p))).tocsr()

def find_patch(side):
    n = data['near']
    f, mask = (n['faces'], n['mask'])
    x = original[:, 0] * (1 - 2 * side)
    plane = np.median(x[mask[side]])
    inner = x > plane + 0.0002
    # Trace the sleeve from the marked openings on the source side of the sewn plane.
    _, labels = connected_components(graph(f, original, inner), directed=False)
    roots, votes = np.unique(labels[mask[2 + side]], return_counts=True)
    assigned = labels == roots[np.argmax(votes)]
    seam = mask[side] | (np.abs(x - plane) < 0.0008) & (original[:, 1] > 1.229)
    faces = f[(assigned | seam)[f].all(1) & assigned[f].any(1)]
    vertices = np.unique(faces)
    return (vertices, np.searchsorted(vertices, faces), seam[vertices])

def compact(p, faces, pin, mouth, extra, cloth):
    g = graph(faces, p)
    selected = []
    current = np.full(len(p), np.inf)
    owner = np.full(len(p), -1)

    def add(i):
        selected.append(int(i))
        d = dijkstra(g, directed=False, indices=i)
        changed = d < current
        current[changed] = d[changed]
        owner[changed] = len(selected) - 1
    for i in [np.flatnonzero(pin)[0]]:
        add(i)
    # Keep samples on the sewing line and around the cuff opening.
    while current[pin].max() > 0.04:
        add(int(np.argmax(np.where(pin, current, -1))))
    while current[mouth].max() > 0.036:
        add(int(np.argmax(np.where(mouth, current, -1))))
    while len(selected) < extra:
        add(np.argmax(current))
    assert current.max() < 0.09
    if cloth is not None:
        # Cover both heavily folded and broad regions, without bridging
        # spatially adjacent layers. Only edges on the actual pattern count.
        seeds = selected.copy()
        selected.clear()
        current.fill(np.inf)
        g = graph(faces, np.column_stack([p, cloth]))
        for i in seeds:
            add(i)
        x, y = abs(cloth[:, 0]), cloth[:, 1]
        # Leave the low hanging panel coarse. Include the return below the seam.
        band = (y > 1.16) | ((x < .24) & (y > 1.04))
        for _ in range(40):
            add(np.argmax(np.where(band & ~pin & ~mouth, current, -1)))
        # Keep the original cells outside of the new sites' influence.
        seeds = selected.copy()
        selected.clear()
        current.fill(np.inf)
        g = graph(faces,p)
        for i in seeds:
            add(i)
    reduced = owner[faces]
    reduced = reduced[np.diff(np.sort(reduced, axis=1), axis=1).min(1) > 0]
    _, keep = np.unique(np.sort(reduced, axis=1), axis=0, return_index=True)
    reduced = reduced[np.sort(keep)]
    used = set(reduced.ravel())
    assert len(used) == len(selected)
    return (np.array(selected), reduced, owner)

def local_map(points, faces, selected, cloth, tri, owner, frozen):
    # Regularize the local barycentric transfer over the actual fine
    # triangle graph. Avoid closest-cell switches along a narrow crease.
    # Keep the real samples on the sewn line and mouth interpolatory.
    from scipy.sparse import diags
    from scipy.sparse.linalg import factorized

    g = graph(faces, np.column_stack([points, cloth]))
    g.data = 1.0 / np.maximum(g.data, 1.0e-6) ** 2
    g = g + g.T
    lap = diags(np.asarray(g.sum(axis=1)).ravel()) - g
    cells, shares, _ = bary_map(points, points[selected], tri, owner)
    data = np.zeros((len(points), len(selected)))
    data[np.arange(len(points))[:, None], cells] = shares
    fixed = selected[frozen[selected]]
    free = np.setdiff1d(np.arange(len(points)), fixed)
    # Resolve assignment noise below one local half-cell on the combined
    # dressed/material metric. Do not change any simulated position.
    operator = lap * 0.022**2
    rhs = data[free] - operator[free][:, fixed] @ data[fixed]
    solve = factorized((operator[free][:, free] + diags(np.ones(len(free)))).tocsc())
    for col in range(len(selected)):
        data[free, col] = solve(rhs[:, col])
    assert np.allclose(data.sum(axis=1), 1.0)
    ids = np.argsort(-data, axis=1, kind="stable")[:, :8]
    weights = np.take_along_axis(data, ids, axis=1)
    return ids, weights / weights.sum(axis=1, keepdims=True)


def bary_map(points, nodes, faces, owners):
    ids = np.empty((len(points), 3), int)
    ws = np.empty((len(points), 3))
    residual = np.empty(len(points))
    for cluster in np.unique(owners):
        ix = np.flatnonzero(owners == cluster)
        ts = faces[(faces == cluster).any(1)]
        a, b, c = nodes[ts].transpose(1, 0, 2)
        d = b - a
        e = c - a
        z = points[ix, None] - a
        dd = (d * d).sum(1)
        ee = (e * e).sum(1)
        de = (d * e).sum(1)
        zd = np.einsum('nmc,mc->nm', z, d)
        ze = np.einsum('nmc,mc->nm', z, e)
        det = np.maximum(dd * ee - de * de, 1e-13)
        v = (ee * zd - de * ze) / det
        w = (dd * ze - de * zd) / det
        raw = np.stack([1 - v - w, v, w], axis=-1)
        weights = np.maximum(raw, 0)
        weights /= weights.sum(-1, keepdims=True)
        projected = np.einsum('nmi,mic->nmc', weights, nodes[ts])
        distance = np.linalg.norm(projected - points[ix, None], axis=2)
        pick = np.argmin(distance, axis=1)
        ids[ix] = ts[pick]
        ws[ix] = weights[np.arange(len(ix)), pick]
        residual[ix] = distance[np.arange(len(ix)), pick]
    return (ids, ws, residual)
coords = {}
pairs = {}
for lod, n in data.items():
    v = np.array(json.loads((work / f'render-{lod}.json').read_text()))
    coords[lod] = v
    shaped = rounded(n['thick'])
    d, k = cKDTree(v).query(shaped)
    if d.max() > 0.0002 or len(np.unique(k)) != len(k):
        print(lod, 'mapping', len(k), len(np.unique(k)), np.percentile(d, [0, 50, 95, 100]))
        raise SystemExit(1)
    pairs[lod] = k.reshape(2, -1).T
for name, mapping in pairs.items():
    np.save(work / f"{name}-shell.npy", mapping[:, 0])
out = {'version': 1, 'panels': [], 'near': [], 'far': []}
near_n = data['near']
far_n = data['far']
mn = {lod: coords[lod][pairs[lod]].mean(1) for lod in ('near', 'far')}
fair_dist, fair_near = cKDTree(near_n['points']).query(far_n['points'])
offset = 0
for side in range(2):
    vertices, faces, pin = find_patch(side)
    p = mn['near'][vertices]
    m = near_n['mask'][2 + side, vertices]
    if opts.rings:
        selected, tri, owner, grid = rings(faces,p,spread[vertices],pin,m,graph,side,opts.rings=="pocket")
    else:
        selected, tri, owner = compact(p, faces, pin, m, opts.nodes, spread[vertices] if opts.folds else None)
    nodes = p[selected]
    if opts.folds:
        ref = baseline['panels'][side]
        if not opts.rings:
            assert pairs['near'][vertices[selected[:125]],0].tolist() == ref['native_sites']
        if not opts.rings:
            assert not pin[selected[125:]].any() and not m[selected[125:]].any()
        ids = vertices[selected]
        cut[side]['heights'] = np.load(work/'spread-0.npy')[ids,1].round(6).tolist()
        cut[side]['offset'] = (fitted[ids]-nodes).round(7).tolist()
    fixed = pin[selected]
    selected_mouth = m[selected] & ~fixed
    incidence = Counter((tuple(sorted((a, b))) for t in tri for a, b in zip(t, np.roll(t, 1))))
    assert max(incidence.values()) <= (2 if opts.folds else 3)
    global_to_local = np.full(len(mn['near']), -1)
    global_to_local[vertices] = np.arange(len(vertices))
    length = np.linalg.norm(nodes[:, None] - nodes[None, :], axis=-1)
    along = dijkstra(graph(tri, nodes), directed=False)
    roots = np.flatnonzero(fixed)
    nearest = roots[np.argmin(along[:, roots], axis=1)]
    reach = [[int(anchor), round(float(along[i, anchor]), 7)] for i, anchor in enumerate(nearest)]
    # Check both the full pattern and reduced surface. A coarse edge can cut
    # across a fold, and a coarse route can also take a longer way around it.
    rim = np.flatnonzero(selected_mouth)
    material_paths = dijkstra(graph(faces, p), directed=False, indices=selected[roots])[:, selected[rim]]
    proxy_paths = along[np.ix_(roots, rim)]
    rim_limits = np.minimum(material_paths, proxy_paths).T
    opening = [[int(node), [[int(root), round(float(length), 7)] for root, length in zip(roots, limits)]]
               for node, limits in zip(rim, rim_limits)]
    # Opposed points across the folded material need separation but no attraction.
    pairs_between_folds = [[i, j, round(min(float(length[i, j]) * 0.59, 0.017), 6)] for i in range(len(nodes)) for j in range(i + 1, len(nodes)) if 0.009 < length[i, j] < 0.057 and along[i, j] > 0.104]
    print('candidate local contacts', len(pairs_between_folds))
    out['panels'].append({'reach': reach, 'opening': opening, 'separation': pairs_between_folds, 'rest': nodes.round(7).tolist(), 'triangles': tri.flatten().tolist(), 'pin_sites': np.where(fixed, pairs['near'][vertices[selected], 0], -1).tolist(), 'cuff': selected_mouth.astype(int).tolist(), 'native_sites': pairs['near'][vertices[selected], 0].tolist()})
    if opts.rings:
        out['panels'][-1]['rings']=grid.tolist()
    print('side', side, 'nodes', len(nodes), 'triangles', len(tri), 'fixed', fixed.sum(), 'cuff', selected_mouth.sum(), 'edges', len(incidence), 'non-manifold', sum((v > 2 for v in incidence.values())))
    if opts.folds:
        sites, shares = local_map(fitted[vertices], faces, selected, spread[vertices], tri, owner, pin | m)
    for lod, which in [('near', vertices), ('far', np.flatnonzero(global_to_local[fair_near] >= 0))]:
        local = np.arange(len(vertices)) if lod == 'near' else global_to_local[fair_near[which]]
        if opts.folds:
            ids, weights = sites[local], shares[local]
            errors = np.linalg.norm(mn[lod][which] - (nodes[ids]*weights[:,:,None]).sum(axis=1),axis=1)
        else:
            ids, weights, errors = bary_map(mn[lod][which], nodes, tri, owner[local])
        print(lod, 'material vertices', len(which), 'bind residual mm', np.percentile(errors, [50, 95, 100]) * 1000)
        for i, pair in enumerate(pairs[lod][which]):
            w = np.rint(weights[i] * 65535).astype(int)
            w[np.argmax(w)] += 65535 - w.sum()
            if opts.folds:
                assert min(w) >= 0 and w.sum() == 65535
                out[lod].append([*pair.tolist(), *(ids[i]+offset).tolist(), *w.tolist()])
            else:
                out[lod].append([*pair.tolist(), *(ids[i] + offset).tolist(), int(w[0]), int(w[1])])
    offset += len(nodes)
for lod in ('near', 'far'):
    rendered_ids = [vertex for row in out[lod] for vertex in row[:2]]
    assert len(rendered_ids) == len(set(rendered_ids)), f"overlapping sleeve bindings for {lod}"
if opts.folds:
    for lod in ('near','far'):
        assert [r[:2] for r in out[lod]] == [r[:2] for r in baseline[lod]]
    for i, panel in enumerate(out['panels']):
        panel['cut'] = {k: cut[i][k] for k in ('heights','offset')}
        for key in ('reach','opening'):
            del panel[key]
opts.destination.write_text(json.dumps(out, separators=(',', ':')) + '\n')
