"""Offline Blender BVH check of the two GLBs. See TRAVELER.md for arguments."""
import json
from pathlib import Path
import struct
import sys
import numpy as np
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[1]
LABELS = {'folded shoulders': 'sleeve', 'knife pleats': 'skirt',
          'Arms': 'arm', 'Legs': 'leg', 'Aoi': 'weapon', 'Waist': 'hips'}


def pieces(path, tube=False, whole=False, coat=False):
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
        if coat and kind=='sleeve':
            def smooth(x):
                x=np.clip(x,0,1)
                return x*x*(3-2*x)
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
        side = name[-1] if kind in ('arm','leg') else ''
        yield kind, side, p, indices.reshape(-1,3).tolist(), weights, joints


def measure(parts, matrices, label, frame):
    trees = {}
    for key, side, p, triangles, w, j in parts:
        xyz = np.einsum('ni,nijk,nj->nk', w, matrices[j], p)
        tree = BVHTree.FromPolygons(xyz.tolist(), triangles, all_triangles=True)
        trees.setdefault(key, []).append((tree, side, triangles, p))
    for cloth, targets in [('sleeve', ('arm','weapon','hips','skirt')), ('skirt', ('leg','weapon'))]:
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
    coat = "--kosode" in logs
    if coat: logs.remove("--kosode")
    tube = "--tube" in logs
    whole = "--whole" in logs
    if whole: logs.remove("--whole")
    if tube: logs.remove("--tube")
    assert logs
    for name in ('TravelFar.glb','Traveler.glb'):
        parts = list(pieces(Path(folder)/name, tube or coat, whole, coat))
        for log in logs:
            frames = 0
            for line in Path(log).read_text().splitlines():
                if not line.startswith('POSE '):
                    continue
                _, frame, values = line.split(' ', 2)
                matrices = np.asarray(json.loads(values))
                assert matrices.shape==(392 if coat else 296 if tube else 80,4,3) and np.isfinite(matrices).all()
                assert int(frame)==frames
                measure(parts, matrices, name+'@'+Path(log).name, frame)
                frames += 1
            assert frames==210
            print('CHECKED', name, log, frames)
