"""Blender: audit identical rest bands before and after enabling the cuff."""
import sys
from pathlib import Path
import gzip
import json
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cloth_contacts import ROOT, pieces, AUDIT


def poses(path, n):
    with gzip.open(path, 'rt') as f:
        m = np.array([json.loads(s.split(' ', 2)[2]) for s in f if s.startswith('POSE ')])
    assert m.shape[1] in n and m.shape == (210, m.shape[1], 4, 3) and np.isfinite(m).all()
    return m


def cuff(path, version):
    return next((p,w,j) for kind,_,p,_,w,j in pieces(path,True,True,True,True,version) if kind=='sleeve')


args = sys.argv[sys.argv.index('--')+1:]
shell = "--shell" in args
if shell: args.remove("--shell")
bell = "--bell" in args
if bell: args.remove("--bell")
a,b = poses(args[0],(719,)),poses(args[1],(1063,) if shell else (793,) if bell else (744,761))
assert np.allclose(a[:, :80], b[:, :80], atol=1e-6, rtol=0)
for m in (a,b):
    m[:, [4,22,23,52]] = m[:, -4:]
if b.shape[1] in (761,793,1063):
    b[:,AUDIT] = b[:,-len(AUDIT):]
else:
    b[:,55] = b[:,-5]
for name in ('Traveler.glb', 'TravelFar.glb'):
    old,new = [cuff(ROOT/'avatar'/name,i) for i in (2,5 if shell else 4 if bell else 3)]
    assert np.array_equal(old[0],new[0])
    p = old[0]
    for sign in (-1,1):
        mask = (p[:,0]*sign>=.26)&(p[:,1]>=.944)&(p[:,1]<=.994)
        for _,w,j in (old,new):
            assert np.allclose(w.sum(1),1)
            print(name,sign,mask.sum(),'fore+drape %, ring %',
                  np.round([100*w[mask][np.isin(j[mask],[5,22,24,41])].sum()/mask.sum(),
                            100*w[mask][j[mask]>=715].sum()/mask.sum()],2))
        o,e = (([-.299848,.94814,-.004055],[-.202554,1.191456,-.036595]) if sign<0 else
               ([.284681,.96218,.147732],[.193199,1.188759,.047627]))
        axis=np.subtract(e,o)
        axis/=np.linalg.norm(axis)
        s=p[:,:3]-o
        h=s@axis
        edge=(np.abs(h)<.031)&(np.linalg.norm(s-h[:,None]*axis,axis=1)<.078)
        for _,w,j in (old,new):
            print("plane",sign,edge.sum(),np.round([100*w[edge][np.isin(j[edge],[5,22,24,41])].sum()/edge.sum(),
                                                    100*w[edge][j[edge]>=715].sum()/edge.sum()],2))
        if sign==1:
            continue
        for i in (0,32,40,90,108,135,150,193):
            u,v = [np.einsum('ni,nijk,nj->nk',w[mask],m[i,j[mask]],p[mask])
                   for (_,w,j),m in ((old,a),(new,b))]
            print(name,i,'drop mm p10/50/90',np.round(np.percentile(1000*(u-v)[:,1],[10,50,90]),2))
