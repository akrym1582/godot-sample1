"""Blender 4.3.2 -b --factory-startup --disable-autoexec -P tools/cloth/arm_coverage.py -- PREFIX ...
Use with tests/cloth_transfer.gd --coverage. A missed outward ray measures
local covering, NOT visibility from a camera. Open cuffs/vents are included.
"""
import sys
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from inspect_transfer import records

for prefix in sys.argv[sys.argv.index('--')+1:]:
    ids, groups, faces = records(prefix+'.arm', 'i1 i1 i3')
    groups = groups.ravel()
    assert len(ids)==len(groups) and len(set(ids.ravel()))==len(ids)
    assert set(groups)=={0,1,2,3}
    print('SAMPLES', prefix, np.bincount(groups), 'faces', len(faces))
    tris=faces.tolist()
    results=[]
    for tick in [0,77,156,*range(218,239),255,316,323,419]:
        skin, normals, shell=records(prefix+'.arm'+str(tick),'f3 f3 f3')
        assert len(normals)==len(ids)==len(skin) and np.isfinite(shell).all()
        tree=BVHTree.FromPolygons(shell.tolist(),tris,all_triangles=True)
        uncovered=np.array([tree.ray_cast(Vector(x),Vector(n),.20)[0] is None
                            for x,n in zip(skin,normals)])
        print('RAY', tick, int(uncovered.sum()), np.bincount(groups[uncovered],minlength=4))
        if 218<=tick<=238:
            results.append(uncovered.sum())
    print('TURN',prefix,'miss/total',sum(results),len(results)*len(ids),
          'peak',max(results),'at',218+int(np.argmax(results)))
