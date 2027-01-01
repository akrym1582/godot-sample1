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

args=sys.argv[sys.argv.index('--')+1:]
# Optional continuous run and turn capture, with units in physics ticks.
run_hz=int(args.pop(0).split('=')[1]) if args[0].startswith('--run-hz=') else None
if run_hz:
    assert run_hz in (30,60,90)
    first,turn,end=[round(t*run_hz/60) for t in (138,218,238)]
    ticks=range(first,end+1)
else:
    turn,end=218,238
    ticks=[0,77,156,*range(turn,end+1),255,316,323,419]
for prefix in args:
    ids, groups, faces = records(prefix+'.arm', 'i1 i1 i3')
    groups = groups.ravel()
    assert len(ids)==len(groups) and len(set(ids.ravel()))==len(ids)
    assert set(groups)=={0,1,2,3}
    print('SAMPLES', prefix, np.bincount(groups), 'faces', len(faces))
    tris=faces.tolist()
    results=[]
    forearms=[]
    for tick in ticks:
        skin, normals, shell=records(prefix+'.arm'+str(tick),'f3 f3 f3')
        assert len(normals)==len(ids)==len(skin) and np.isfinite(shell).all()
        tree=BVHTree.FromPolygons(shell.tolist(),tris,all_triangles=True)
        uncovered=np.array([tree.ray_cast(Vector(x),Vector(n),.20)[0] is None
                            for x,n in zip(skin,normals)])
        print('RAY', tick, int(uncovered.sum()), np.bincount(groups[uncovered],minlength=4))
        if run_hz:
            forearms.append(int(np.count_nonzero(uncovered & ((groups==1)|(groups==3)))))
        if turn<=tick<=end:
            results.append(uncovered.sum())
    print('TURN',prefix,'miss/total',sum(results),len(results)*len(ids),
          'peak',max(results),'at',turn+int(np.argmax(results)))
    if run_hz:
        for name,offset,count in [('RUN',first,turn-first),('TURN',turn,end-turn+1)]:
            data=forearms[offset-first:offset-first+count]
            print('FOREARMS',name,prefix,'samples',len(data),'peak',max(data),
                  'at',offset+int(np.argmax(data)),'mean',round(float(np.mean(data)),2))
