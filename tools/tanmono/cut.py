"""All dimensions in mm. Make immutable 2D sewing-line coordinates BEFORE posing."""
import numpy as np
from pathlib import Path
import argparse,json

# Transverse take-up per half on the nine longitudinal stations. The
# bend station (u=142.5) retains more ease than the forearm crest.
OUTER_TAKE_UP_MM = (0., 9., 19., 23., 31., 36., 32., 19., 0.)
OUTER_BAND_MM = 168.


def cut(cuff_takein=0., outer_cut=False):
    uv=[]; names=[]; faces=[]; chains=[]; seams=[]; layout={}; ids={}; bends=[]
    def pt(n,i,j,x,y):
        key=(n,i,j)
        assert key not in ids
        k=len(uv);ids[key]=k;uv.append((x,y));names.append(n)
        return k
    def mark(label,line):
        chains.append(dict(name=label,ids=list(line)))
    def sew(label,a,b):
        def d(ids):return np.linalg.norm(np.diff(np.array(uv)[ids],axis=0),axis=1)
        a,b=list(a),list(b)
        assert len(a)==len(b) and np.allclose(d(a),d(b),atol=1e-8)
        seams.append(dict(name=label,a=a,b=b,mm=float(sum(d(a)))))
    def grid(n,w,h):
        for j in range(-h,h):
            for i in range(w):
                q=[ids.get((n,i+di,j+dj)) for di,dj in ((0,0),(1,0),(1,1),(0,1))]
                if all(k is not None for k in q):faces.append(q)
    def line(n,col,first,last):
        return [ids[n,col,i] for i in range(first,last+1)]
    neck=[]
    for idx,s in enumerate('LR'):
        m='Migoro'+s; k='Okumi'+s; a='Sode'+s
        # position of sewing-line origin within bolt, raw block incl. 10 mm turn
        layout[m]=[10,10+860*idx,290,860]
        layout[k]=[10+128*idx,4130,128,272]
        layout[a]=[10,1730+1196*idx,400,1196]
        for j in range(-10,11):
            for i in range(10):
                x=30*i
                if j>0 and i<2:continue
                if j>0:x=270-(9-i)*(270-max(0,60-j*15))/7
                pt(m,i,j,x,420+42*j)
        grid(m,9,10)
        mark('Katayama'+s,[ids[m,i,0] for i in range(2,10)])
        # a triangular okumi top on a rectangular blank
        for j in range(7):
            for i in range(j+1):pt(k,i,j,108-i*18,j*42)
        for j in range(6):
            for i in range(j):
                faces.append([ids[k,i,j],ids[k,i+1,j],ids[k,i+1,j+1],ids[k,i,j+1]])
            faces.append([ids[k,j,j],ids[k,j+1,j+1],ids[k,j,j+1]])
        sew('Okumi'+s,line(m,2,4,10),line(k,0,0,6))
        for j in range(-10,11):
            y=42*min(5,abs(j))+75.6*max(0,abs(j)-5)
            for i in range(9):
                across=np.clip((i-4)/4,0,1)
                across=across*across*(3-2*across)
                shape=y if abs(j)<=5 else 210*(588-y)/378
                fitted=y-cuff_takein*across*shape
                if outer_cut:
                    # Keep the fold and all sleeve end stations. Take
                    # width only from the upper belt of each half. The
                    # whole lower bag keeps its depth below that belt.
                    fitted -= OUTER_TAKE_UP_MM[i] * min(1., y/OUTER_BAND_MM)
                pt(a,i,j,47.5*i,588+np.sign(j)*fitted)
        grid(a,8,10)
        mark('Sodeyama'+s,[ids[a,i,0] for i in range(9)])
        sew('Sodetsuke'+s,line(a,0,-5,5),line(m,9,-5,5))
        mark('Sodeguchi'+s,line(a,8,-5,5))
        for sign in [-1,1]:
            mark('Furi'+s,[ids[a,0,j*sign] for j in range(5,11)])
            mark('Miyatsukuchi'+s,[ids[m,9,j*sign] for j in range(5,8)])
        for label,n,i,start in [('Wakinui',m,9,7),('CuffBelow',a,8,5)]:
            sew(label+s,line(n,i,start,10),[ids[n,i,-j] for j in range(start,11)])
        sew('Sodeshita'+s,[ids[a,i,10] for i in range(9)],[ids[a,i,-10] for i in range(9)])
        neck.append([ids[m,i,0] for i in range(3)]+line(m,2,1,4)+[ids[k,i,i] for i in range(1,7)])
    sew('Senui',line('MigoroL',0,-10,0),line('MigoroR',0,-10,0))
    # Each neckline segment belongs to exactly one cut piece.
    path=neck[0][::-1]+neck[1][1:]
    l=[0.]
    for j in range(1,len(path)):
        u,v=path[j-1:j+1]
        if names[u]!=names[v]:
            if names[v].startswith('Okumi'):u=ids[names[v],0,0]
            elif names[u].startswith('Okumi'):v=ids[names[u],0,0]
            else:u=ids['MigoroR',0,0]
        l.append(l[-1]+np.linalg.norm(np.subtract(uv[u],uv[v])))
    layout['Eri']=[266,4130,88,l[-1]+20]
    for j,y in enumerate(l):
        for i in range(3):pt('Eri',i,j,17*i,float(y))
    grid('Eri',2,len(l)-1)
    # The collar fold consumes another 34 mm on the underside
    seams.append(dict(name='Eri',a=path,b=line('Eri',0,0,len(l)-1),mm=l[-1],segments=np.diff(l).tolist()))
    mark('EriFold',line('Eri',2,0,len(l)-1))
    mapping=list(range(len(uv)))
    def root(i):
        while i!=mapping[i]:i=mapping[i]
        return i
    for s in seams:
        for a,b in zip(s['a'],s['b']):mapping[root(b)]=root(a)
    unique,bind=np.unique([root(i) for i in mapping],return_inverse=True)
    assert all(len(set(bind[q]))==len(q) for q in faces)
    for i,j,k in ids:
        for di,dj in [(1,0),(0,1)]:
            if (i,j-di,k-dj) in ids and (i,j+di,k+dj) in ids:
                bends.append([ids[i,j-di,k-dj],ids[i,j,k],ids[i,j+di,k+dj]])
    result = dict(mm=uv,faces=faces,bends=bends,names=names,bind=bind.tolist(),seams=seams,
                  marks=chains,layout=layout,cuff_takein=cuff_takein,bolt=[400,4140+l[-1]],grid=[list(k) for k in ids])
    if outer_cut:
        result["outer_cut"] = {
            "take_up_per_half_mm": OUTER_TAKE_UP_MM,
            "take_up_band_mm": OUTER_BAND_MM,
            "fold_mm": 588.,
        }
    return result
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination",type=Path)
    parser.add_argument("--cuff-takein",type=float,default=0.)
    parser.add_argument("--outer-cut",action="store_true")
    args=parser.parse_args()
    if not 0.<=args.cuff_takein<=.12:
        parser.error("Take-in must be a fraction between 0 and .12.")
    c=cut(args.cuff_takein,args.outer_cut)
    print(c['bolt'],[(s['name'],round(s['mm'],2)) for s in c['seams']])
    (args.destination/'pattern.json').write_text(json.dumps(c,ensure_ascii=False,indent=1))
