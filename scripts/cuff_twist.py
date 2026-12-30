"""Measure the roll of the skinned cuff on a fixed set of Lite vertices."""
from pathlib import Path
import gzip
import json
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cloth_contacts import AUDIT, ROOT, pieces


def measure(path, p, w, j, version):
    vertices = {}
    with gzip.open(path, 'rt') as stream:
        for line in stream:
            if not line.startswith('POSE '):
                continue
            _, frame, data = line.split(' ', 2)
            f = int(frame)
            if f not in (48, 76, 120, 154, 177, 209):
                continue
            a = np.array(json.loads(data))
            assert len(a) in ((1063,) if version==5 else (793,) if version==4 else (744,761))
            copied = AUDIT if len(a) in (761,793,1063) else AUDIT[-5:]
            a[copied] = a[-len(copied):]
            vertices[f] = np.einsum('ni,nijk,nj->nk', w, a[j], p)
    for f, g in [(48, 76), (120, 154), (177, 209)]:
        a, b = vertices[f], vertices[g]
        # Best-fit rigid rotation after removing translation. Disallow reflection.
        u, _, v = np.linalg.svd((a-a.mean(0)).T @ (b-b.mean(0)))
        u[:, -1] *= np.sign(np.linalg.det(u @ v))
        angle = np.arccos(np.clip((np.trace(u @ v)-1)/2, -1., 1.))
        print(f, g, 'mm p50/95', np.round(np.percentile(np.linalg.norm(a-b, axis=1)*1000, [50,95]),3),
              'degrees', round(np.rad2deg(angle),3))


for name in ['Traveler','TravelFar']:
    p,w,j = next((p,w,j) for k,_,p,_,w,j in
                 pieces(ROOT/('avatar/'+name+'.glb'), True, True, True, True, 3) if k=='sleeve')
    mask = (p[:,0]<0) & ((w*(j>=715)).sum(1)>.9999)
    # Freeze the original mask even if more facing vertices now share the rim.
    version = 3
    for path in sys.argv[sys.argv.index('--')+1:]:
        if path == '--bell':
            version = 4
            continue
        if path == "--shell":
            version = 5
            continue
        if version >= 4:
            rest,w,j = next((p,w,j) for k,_,p,_,w,j in
                            pieces(ROOT/('avatar/'+name+'.glb'), True, True, True, True, version) if k=='sleeve')
            assert np.array_equal(rest,p)
        print(name, path, mask.sum())
        measure(path, p[mask], w[mask], j[mask], version)
