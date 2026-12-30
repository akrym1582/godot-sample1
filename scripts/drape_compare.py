"""Run in Blender. Same unmodified render vertices, old and new cloth maps."""
import gzip
import json
from pathlib import Path
import sys
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cloth_contacts import ROOT, pieces


def matrices(path, width):
    log = gzip.open if path.endswith('.gz') else open
    with log(path, 'rt') as f:
        a = np.asarray([json.loads(row.split(' ', 2)[2]) for row in f if row.startswith('POSE ')])
    assert a.shape == (210, width, 4, 3) and np.isfinite(a).all()
    return a


def surface(name, part, new):
    return next((p, w, j) for key, _, p, _, w, j in
                pieces(ROOT/'avatar'/name, True, True, True, True, new) if key == part)


def posed(table, data, mask):
    p, weights, indices = (a[mask] for a in data)
    return np.stack([np.einsum('ni,nijk,nj->nk', weights, m[indices], p) for m in table])


def compare(name, a, b, lift):
    kind = 'sleeve' if lift else 'skirt'
    old, new = (surface(name, kind, mode) for mode in (False, True))
    p = old[0]
    assert np.array_equal(p, new[0])
    if lift:
        for h in (1.29, 1.19, 1.11, 1.01):
            mask = (abs(p[:, 1]-h) < .033) & (p[:, 0] < -.153)
            x, y = (posed(table, data, mask) for table, data in ((a, old), (b, new)))
            delta = np.percentile(x[:, :, 1], 5, axis=1)-np.percentile(y[:, :, 1], 5, axis=1)
            print('DROP mm', name, h, mask.sum(), (1000*delta[[0, 40, 75, 100, 135, 209]]).round(2),
                  'hold max mm', round(1000*abs(y[135]-y[100]).max(), 3))
    else:
        mask = p[:, 1] < .749
        def hem(table, data):
            q = posed(table, data, mask)
            local = (q-table[:, 0, None, 3]) @ table[:, 0, :3].transpose(0, 2, 1)
            return local[:, :, 1], np.linalg.norm(local[:, :, [0, 2]]-[-.013, -.004], axis=2)
        y, r = hem(a, old)
        z, s = hem(b, new)
        for i, (dy, dr) in enumerate(zip(1000*(z-y), 1000*(s-r))):
            print('HEM mm', name, mask.sum(), i, np.round([dy.min(), dy.mean(), dy.max(), dr.mean()], 2))


mode, before, after = sys.argv[sys.argv.index('--')+1:]
assert mode in ('lift', 'jump')
old, new = matrices(before, 557), matrices(after, 563)
assert np.allclose(old[:, :80], new[:, :80], atol=1e-6, rtol=0)
for m in (old, new):
    m[:, [4, 22, 23, 52]] = m[:, -4:]
for lod in ('Traveler.glb', 'TravelFar.glb'):
    compare(lod, old, new, mode == 'lift')
