"""Offline Blender BVH check of the two GLBs. See TRAVELER.md for arguments."""
import json
import gzip
from pathlib import Path
import struct
import sys
import numpy as np
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[1]
LABELS = {'folded shoulders': 'sleeve', 'knife pleats': 'skirt',
          'Arms': 'arm', 'Legs': 'leg', 'Aoi': 'weapon', 'Waist': 'hips'}


def pieces(path, tube=False, whole=False, coat=False, wrap=False, gusset=False):
    # Only the tightly packed buffers written by traveler_glb.py.
    raw = path.read_bytes()
    size = struct.unpack_from('<I', raw, 12)[0]
    doc = json.loads(raw[20:20+size])

    def read(index):
        a = doc['accessors'][index]
        view = doc['bufferViews'][a['bufferView']]
        dtype = {5121:'u1', 5123:'<u2', 5125:'<u4', 5126:'<f4'}[a['componentType']]
        return np.frombuffer(raw, dtype, offset=28+size+view['byteOffset'],
                             count=view['byteLength']//np.dtype(dtype).itemsize).reshape(a['count'], -1)

    spans = json.loads((ROOT/'build'/(path.name+'.json')).read_text())
    for name, (slot, start, count) in spans.items():
        kind = next((v for k,v in LABELS.items() if k in name), None)
        if not kind:
            continue
        mesh = doc['meshes'][slot]['primitives'][0]
        a = mesh['attributes']
        tri = read(mesh['indices']).reshape(-1,3).astype(int)
        tri = tri[(tri[:,0]>=start) & (tri[:,0]<start+count)]
        assert tri.min()>=start and tri.max()<start+count
        positions = read(a['POSITION'])
        # Rest-height bands, in metres. Keep the historical lower-sleeve
        # region separate from the opening. No face culling by camera.
        height = positions[tri,1].max(1)
        if not whole and kind in ('sleeve','skirt'):
            tri = tri[height<.99]
        if not whole and kind=='sleeve':
            tri = tri[positions[tri,1].max(1)>.64]
        if not whole and kind=='leg':
            tri = tri[height>.49]
        vertices, indices = np.unique(tri, return_inverse=True)
        p = np.column_stack([positions[vertices], np.ones(len(vertices))])
        weights, joints = [np.hstack([read(a[prefix+str(i)])[vertices]
                                     for i in range(1+int('WEIGHTS_1' in a))])
                           for prefix in ('WEIGHTS_', 'JOINTS_')]
        if tube and kind=='skirt':
            y = np.clip((1.006-p[:,1])/.30,0,1)
            a = np.arctan2((p[:,0]+.013)/(.169+.048*y),(p[:,2]+.004-.014*y)/(.122+.028*y))
            u = a*24/(2*np.pi)%24
            col = u.astype(int)
            row = np.minimum(7,(y*8).astype(int))
            t,v = u-col,y*8-row
            l,r = row*24+col+80,row*24+(col+1)%24+80
            joints = np.stack([l,r,l+24,r+24],axis=1)
            weights = np.stack([(1-t)*(1-v),t*(1-v),(1-t)*v,t*v],axis=1)
        if whole and kind=='sleeve' and gusset==5:
            # silk.gdshader relies on a real inner facing on this material.
            edges = np.vstack([tri[:, [i, (i+1)%3]] for i in range(3)])
            _, mapping, counts = np.unique(np.sort(edges, axis=1), axis=0,
                                          return_inverse=True, return_counts=True)
            assert np.all(counts==2), 'open or non-manifold kosode'
            assert not np.any(np.bincount(mapping.ravel(), weights=np.sign(
                edges[:, 0]-edges[:, 1]))), 'inconsistent kosode winding'
        if coat and kind=='sleeve':
            def smooth(x):
                x=np.clip(x,0,1)
                return x*x*(3-2*x)
            if wrap and gusset in (2,3,4,5):
                axis=.15+.235*(1.413-p[:,1])+.165*np.maximum(1.19-p[:,1],0.)-.01*(p[:,0]>0)
                v=np.clip((axis+.031-abs(p[:,0]))/.10,0,1)
                loose=smooth((v-.18)/.78)*smooth((abs(p[:,0])-.125)/.033)
                loose*=smooth((p[:,1]-.795)/.182)*(1-smooth((p[:,1]-1.355)/.043))
                loose*=1-smooth((abs(p[:,0])-.219)/.041)*(1-smooth((p[:,1]-.994)/.086))
                channels=np.full(80,-1)
                channels[[23,24,41,4,5,22]]=np.arange(6)
                channel=channels[joints]
                x=np.clip((1.345-p[:,1])/.415,0,1)*8
                y=np.maximum(0.,v*3-1.)
                c=np.minimum(x.astype(int),7)
                r=np.minimum(y.astype(int),1)
                n=553+(np.maximum(channel,0)*3+r[:,None])*9+c[:,None]
                f,t=x-c,y-r
                share=loose[:,None]*(channel>=0)
                area=np.stack([(1-f)*(1-t),f*(1-t),(1-f)*t,f*t],axis=1)
                weights=np.hstack([weights*(1-share),((weights*share)[:,:,None]*area[:,None,:]).reshape(len(p),-1)])
                joints=np.hstack([joints,(n[:,:,None]+[0,1,9,10]).reshape(len(p),-1)])
                order=np.argsort(-weights,axis=1,kind='stable')[:,:8]
                weights=np.take_along_axis(weights,order,axis=1)
                joints=np.take_along_axis(joints,order,axis=1)
                weights/=weights.sum(1,keepdims=True)
            elif wrap and gusset:
                axis=.15+.235*(1.413-p[:,1])+.165*np.maximum(1.19-p[:,1],0.)-.01*(p[:,0]>0)
                loose=(1-smooth((abs(p[:,0])-axis+.030)/.067))*smooth((abs(p[:,0])-.123)/.04)
                loose*=smooth((p[:,1]-.752)/.203)*(1-smooth((p[:,1]-1.33)/.078))
                loose*=1-smooth((abs(p[:,0])-.219)/.041)*(1-smooth((p[:,1]-.994)/.086))
                copies=np.full(80,-1)
                copies[[23,24,41,4,5,22]]=np.arange(553,559)
                extra=copies[joints]
                share=np.where(extra>=0,loose[:,None],0.)
                weights=np.hstack([weights*(1-share),weights*share])
                joints=np.hstack([joints,np.maximum(0,extra)])
                order=np.argsort(-weights,axis=1,kind='stable')[:,:8]
                weights=np.take_along_axis(weights,order,axis=1)
                joints=np.take_along_axis(joints,order,axis=1)
                weights/=weights.sum(1,keepdims=True)
            if gusset>=3:
                # Same bind-plane polar interpolation as cuff.gd.
                left=p[:,0]>0
                wrist=np.where(left[:,None],[.284681,.96218,.147732],[-.299848,.94814,-.004055])
                y=np.where(left[:,None],[.193199,1.188759,.047627],[-.202554,1.191456,-.036595])-wrist
                y/=np.linalg.norm(y,axis=1)[:,None]
                x=np.cross(y,[0,0,1])
                x/=np.linalg.norm(x,axis=1)[:,None]
                d=p[:,:3]-wrist
                along=(d*y).sum(1)
                r=np.linalg.norm(d-y*along[:,None],axis=1)
                share=(1-smooth((abs(along)-.031)/.068))*(1-smooth((r-.078)/.038))
                if gusset>=4:
                    outer=smooth(((d*x).sum(1)*np.where(left,1.,-1.)-.022)/.049)
                    gain=outer*smooth((along+.050)/.062)*(1-smooth((along-.072)/.127))*(1-smooth((r-.102)/.038))
                    band=np.floor(gain*8+.5).astype(int)
                    for side, pair in enumerate(((24,41),(5,22))):
                        for part, src in enumerate(pair):
                            mask=(left==(side==0)) & (band>0)
                            joints=np.where(mask[:,None] & (joints==src),739+(side*2+part)*8+band[:,None]-1,joints)
                u=(np.arctan2((d*np.cross(x,y)).sum(1),(d*x).sum(1))*12/(2*np.pi)-.5)%12
                col=u.astype(int)
                weights*=1-share[:,None]
                for k in range(2):
                    idx=np.arange(len(p)),weights.argmin(1)
                    w=share*((u-col) if k else (1-u+col))
                    joints[idx]=np.where(w>weights[idx],715+(~left)*12+(col+k)%12,joints[idx])
                    weights[idx]=np.maximum(weights[idx],w)
                weights/=weights.sum(1,keepdims=True)
            taper=smooth((.81-p[:,1])/.27)
            left=p[:,0]>0
            start=np.where(left,-.068+.12*taper,-.225+.073*taper)
            span=np.where(left,.235-.171*taper,.232-.174*taper)
            u=np.clip((p[:,2]-start)/span,0,1)
            depth=1.022-.156*u-p[:,1]
            v=7*np.clip(depth/(1.022-.156*u-.546),0,1)
            opening=np.where(left,.017*u,.029*smooth((u-.57)/.33))
            free=smooth((depth-.01-opening)/(.126-opening*.29))*smooth((np.abs(p[:,0])-.135)/.052)
            u*=5
            row=np.minimum(v.astype(int),6)
            col=np.minimum(u.astype(int),4)
            l=296+48*(~left)+row*6+col
            x,y=u-col,v-row
            joints=np.hstack([joints,np.stack([l,l+1,l+6,l+7],axis=1)])
            weights=np.hstack([weights*(1-free[:,None]),free[:,None]*np.stack([(1-x)*(1-y),x*(1-y),(1-x)*y,x*y],axis=1)])
            order=np.argsort(-weights,axis=1,kind="stable")[:,:8]
            joints=np.take_along_axis(joints,order,axis=1)
            weights=np.take_along_axis(weights,order,axis=1)
            weights/=weights.sum(1,keepdims=True)
            assert np.allclose(weights.sum(1),1,atol=1e-4)
            if gusset==5:
                ax=.15+.235*(1.413-p[:,1])+.165*np.maximum(1.19-p[:,1],0.)-.01*left
                dy=np.abs(p[:,0])-ax
                u=np.clip((1.409-p[:,1])/.46,0,1)
                z=np.where(left,.002+.146*u*u,-.017-.018*np.sin(np.pi*u))
                face=np.clip((p[:,2]-z)/.070,-1,1)
                dist=np.clip((.089-dy)/.054,0,4)
                v=4+face*np.maximum(dist,smooth(abs(p[:,2]-z)/.055))
                share=smooth((np.abs(p[:,0])-.133)/.033)*smooth((p[:,1]-1.014)/.100)*(1-smooth((p[:,1]-1.338)/.061))
                share*=smooth((dy+.091)/.082)*(free<=0)
                share*=smooth((np.hypot(dy,p[:,2]-z)-.069)/.029)
                u*=8
                v*=.5
                col=np.minimum(v.astype(int),3)
                row=np.minimum(u.astype(int),7)
                src=np.full(793,-1)
                src[[23,24,41,4,5,22]]=np.arange(6)
                channel=src[joints]
                n=771+(np.maximum(channel,0)*9+row[:,None])*5+col[:,None]
                x,y=v-col,u-row
                fraction=share[:,None]*(channel>=0)
                corner=np.stack([(1-x)*(1-y),x*(1-y),(1-x)*y,x*y],axis=1)
                joints=np.hstack([joints,(n[:,:,None]+[0,1,5,6]).reshape(len(p),-1)])
                weights=np.hstack([weights*(1-fraction),((weights*fraction)[:,:,None]*corner[:,None,:]).reshape(len(p),-1)])
                order=np.argsort(-weights,axis=1,kind='stable')[:,:8]
                weights=np.take_along_axis(weights,order,axis=1)
                joints=np.take_along_axis(joints,order,axis=1)
                weights/=weights.sum(1,keepdims=True)
        if wrap and kind in ('sleeve','collar','under'):
            def ramp(x,lo,hi):
                f=np.clip((x-lo)/(hi-lo),0,1)
                return f*f*(3-2*f)
            v=np.clip((p[:,1]-1.152)/.296,0,1)
            edge=-.88+1.32*v
            a=np.arctan2((p[:,0]+.012)/.14,(p[:,2]-.004)/.10)
            a+=2*np.pi*((a<np.minimum(0,edge)) | ((kind=='under') & (a<np.maximum(0,-edge))))
            u=np.clip((a-edge)/(2*np.pi-2*edge),0,1)*20
            v*=6
            free=(1-ramp(abs(p[:,0]+.012),.086,.158))*ramp(p[:,1],1.13,1.20)*(1-ramp(p[:,1],1.375,1.46))
            row=np.minimum(v.astype(int),5)
            col=np.minimum(u.astype(int),19)
            l=392+row*21+col
            x,y=u-col,v-row
            joints=np.hstack([joints,np.stack([l,l+1,l+21,l+22],axis=1)])
            weights=np.hstack([weights*(1-free[:,None]),free[:,None]*np.stack([(1-x)*(1-y),x*(1-y),(1-x)*y,x*y],axis=1)])
            order=np.argsort(-weights,axis=1,kind="stable")[:,:8]
            joints=np.take_along_axis(joints,order,axis=1)
            weights=np.take_along_axis(weights,order,axis=1)
            weights/=weights.sum(1,keepdims=True)
        if wrap and kind in ('tieL','tieR'):
            u=np.clip((1.147-p[:,1])/(.393 if kind=='tieL' else .299),0,1)*6
            j=np.minimum(u.astype(int),5)
            l=539+7*(kind=='tieR')+j
            joints=np.stack([l,l+1],axis=1)
            weights=np.stack([1-(u-j),u-j],axis=1)
        side = name[-1] if kind in ('arm','leg') else ''
        yield kind, side, p, indices.reshape(-1,3).tolist(), weights, joints


AUDIT = [24,41,56,58,70,68,60,69,67,5,53,59,79,77,61,78,76,55,4,22,23,52]


def measure(parts, matrices, label, frame):
    trees = {}
    cloth = matrices
    if len(matrices) in (557,563,719,744,761,793,1063):
        cloth = matrices.copy()
        cloth[[4,22,23,52]]=matrices[-4:]
        if len(matrices) in (761,793,1063): cloth[AUDIT]=matrices[-len(AUDIT):]
        if len(matrices)==744: cloth[55]=matrices[-5]
    for key, side, p, triangles, w, j in parts:
        xyz = np.einsum('ni,nijk,nj->nk', w, (cloth if key=="sleeve" else matrices)[j], p)
        tree = BVHTree.FromPolygons(xyz.tolist(), triangles, all_triangles=True)
        trees.setdefault(key, []).append((tree, side, triangles, p))
    checks=[('sleeve', ('arm','weapon','hips','skirt')), ('skirt', ('leg','weapon'))]
    if 'collar' in trees:
        checks.extend([('sleeve',('collar','under','obi')),('collar',('under',)),
                       ('tieL',('skirt','leg','sleeve','weapon')),('tieR',('skirt','leg','sleeve','weapon'))])
    for cloth, targets in checks:
        (fabric, _, triangles, p), = trees[cloth]
        for target in targets:
            for collider, side, _, _ in trees[target]:
                pairs = fabric.overlap(collider)
                if not pairs:
                    continue
                faces = [i for i,_ in pairs]
                lower = sum(max(p[triangles[i],1])<.84 and np.mean(p[triangles[i],0])<0
                            for i in faces)
                print('CONTACT', label, frame, cloth, target+side, len(pairs), len(set(faces)), lower)


if __name__ == '__main__':
    folder, *logs = sys.argv[sys.argv.index('--')+1:]
    wrap = "--wafuku" in logs
    if wrap: logs.remove("--wafuku")
    if "--layers" in logs:
        logs.remove("--layers")
        LABELS.update({'crossed collar':'collar','undercollar':'under','indigo sash':'obi',
                       'sash ends L':'tieL','sash ends R':'tieR'})
    coat = "--kosode" in logs
    if coat: logs.remove("--kosode")
    tube = "--tube" in logs
    whole = "--whole" in logs
    if whole: logs.remove("--whole")
    if tube: logs.remove("--tube")
    if "--shell" in logs: logs.remove("--shell")
    if "--bell" in logs: logs.remove("--bell")
    if "--ring" in logs: logs.remove("--ring")
    if "--bag" in logs: logs.remove("--bag")
    if "--gusset" in logs: logs.remove("--gusset")
    assert logs
    for name in ('TravelFar.glb','Traveler.glb'):
        gusset = 5 if "--shell" in sys.argv else 4 if "--bell" in sys.argv else 3 if "--ring" in sys.argv else 2 if "--bag" in sys.argv else "--gusset" in sys.argv
        parts = list(pieces(Path(folder)/name, tube or coat or wrap, whole, coat or wrap, wrap, gusset))
        for log in logs:
            frames = 0
            reader = gzip.open if log.endswith('.gz') else open
            for line in reader(log, 'rt'):
                if not line.startswith('POSE '):
                    continue
                _, frame, values = line.split(' ', 2)
                matrices = np.asarray(json.loads(values))
                expected = ((1063,) if gusset==5 else (793,) if gusset==4 else (744,761) if gusset==3 else (719,) if gusset==2 else (563,) if gusset else (553,557)) if wrap else (392 if coat else 296 if tube else 80,)
                assert len(matrices) in expected and matrices.shape[1:]==(4,3) and np.isfinite(matrices).all()
                assert int(frame)==frames
                measure(parts, matrices, name+'@'+Path(log).name, frame)
                frames += 1
            assert frames==210
            print('CHECKED', name, log, frames)
