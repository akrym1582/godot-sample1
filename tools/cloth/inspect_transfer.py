"""Read the binary stream from tests/cloth_transfer.gd (float32 / int32)."""
from pathlib import Path
import sys
import numpy as np

def records(path, layout):
    with open(path,'rb') as f:
        for spec in layout.split():
            n=int.from_bytes(f.read(4),'little')
            assert n
            yield np.frombuffer(f.read(n),'<'+spec[0]+'4').reshape(-1,int(spec[1:]))
        assert not f.read(1)

def inspect(prefix):
    t,e,v,j,w,f,r,m,tri,inv,seam,pairs,blouse,bones,weights,idx,start=records(
        prefix+'.mesh','f3 f4 f3 i4 f4 i3 f3 f3 i3 f1 i1 i2 f3 i8 f8 i3 i1')
    assert len(t)==216 and len(m)==330 and len(tri)==585
    assert j.min()>=0 and j.max()<216 and np.allclose(w.sum(1),1,atol=.0001)
    assert np.array_equal(weights[pairs[:,0]],weights[pairs[:,1]])
    assert np.array_equal(bones[pairs[:,0]],bones[pairs[:,1]])
    assert np.allclose(weights[pairs[:,0]].sum(1),1,atol=.0002)
    assert np.all((bones[pairs]>=start)&(bones[pairs]<start+330))
    print(prefix,'skirt',len(v),len(f),'coat',len(blouse),len(idx),'sleeve pairs',len(pairs))
    for points,faces in [(m,tri),(r,tri),(v,f)]:
        edges,c=np.unique(np.sort(np.vstack([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]]),axis=1),axis=0,return_counts=True)
        d=np.linalg.norm(points[edges[:,0]]-points[edges[:,1]],axis=1)*1000
        print('edges/boundary/nonmanifold',len(edges),sum(c==1),sum(c>2),'mm',np.round(np.percentile(d,[0,50,95,100]),2))
    p=(t[j]*w[:,:,None]).sum(1)
    print('draw to belt % / skirt offsets mm',np.round((w*(j<24)).sum(1).mean()*100,2),np.round(np.percentile(np.linalg.norm(v-p,axis=1)*1000,[50,95,100]),2))
    print('supports',sum(seam[:,0]>=0),sum((seam[:,0]<0)&(inv[:,0]==0)),'faces each sleeve',sum(tri[:,0]<165),sum(tri[:,0]>=165))
    lengths=lambda a:np.linalg.norm(a[edges[:,0]]-a[edges[:,1]],axis=1)
    edges=np.unique(np.sort(np.vstack([tri[:,[0,1]],tri[:,[1,2]],tri[:,[2,0]]]),axis=1),axis=0)
    fixed=(inv[edges,0]==0).sum(1)==2
    ref=lengths(m)
    print("fixed edges",sum(fixed),"max spread/dressed",round(float(max(ref/lengths(r))),2))
    print('added sample faces',sum(((tri%165)>=125).any(1)))
    print('active draw slots mean,max',np.round(np.mean((weights[pairs[:,0]]>0).sum(1)),2),np.max((weights[pairs[:,0]]>0).sum(1)))
    for frame in (0,14,77,156,227,228,229,230,231,232,233,254,255,256,316,323,380,419):
        if not Path(prefix+'.'+str(frame)).exists(): continue
        skirt,sleeve=records(prefix+'.'+str(frame),'f3 f3')
        moved=v+((skirt-t)[j]*w[:,:,None]).sum(1)
        hem=moved[v[:,1]<v[:,1].min()+.015]
        area=lambda a:np.linalg.norm(np.cross(a[tri[:,1]]-a[tri[:,0]],a[tri[:,2]]-a[tri[:,0]]),axis=1)
        ratio=area(sleeve)/area(m)
        actual=lengths(sleeve)
        k=np.argmax((actual-ref)*fixed)
        print(frame,"material p95/max",np.round(np.percentile(actual/ref,[95,100]),3),
              "largest fixed gain",edges[k],np.round([ref[k]*1000,actual[k]*1000],2))
        print(frame,'skirt hem span xyz, mean y (mm)',np.round(np.ptp(hem,axis=0)*1000,1),round(float(hem[:,1].mean())*1000,1),
              'sleeve area p05/50/95',np.round(np.percentile(ratio,[5,50,95]),3),'below .04',sum(ratio<.04))
    times,=records(prefix+'.time','f4')
    print('step / whole tick ms, median p95',np.round(np.percentile(times[:,1:3], [50,95],axis=0)/1000,2),'max draft',times[:,3].max())

if __name__=='__main__':
    for path in sys.argv[1:]: inspect(path)
