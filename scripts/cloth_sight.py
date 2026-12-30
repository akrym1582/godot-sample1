"""Blender diagnostic. Test line of sight to sleeve crossings from four sides."""
from pathlib import Path
import json
import sys

import numpy as np
from mathutils import Vector, geometry
from mathutils.bvhtree import BVHTree

sys.path.insert(0,str(Path(__file__).resolve().parent))
from cloth_contacts import LABELS, pieces, ROOT


def crossing(a,b):
    # Midpoint of the actual shared segment, not the centre of a triangle.
    points=[]
    for source,target in [(a,b),(b,a)]:
        for i in range(3):
            start=source[i-1]
            edge=source[i]-start
            if edge.length<1e-7: continue
            hit=geometry.intersect_ray_tri(*target,edge,start,True)
            if hit is not None and (hit-start).length<=edge.length+1e-6:
                points.append(hit)
    if len(points)>=2:
        return (points[0]+points[1])*.5


def inspect(parts,m,lod,frame):
    cloth=m.copy()
    if len(m) in (557,563,719,744,761,793,1063):
        cloth[[4,22,23,52]]=m[-4:]
        if len(m) in (761,793,1063):
            from cloth_contacts import AUDIT
            cloth[AUDIT]=m[-len(AUDIT):]
        if len(m)==744: cloth[55]=m[-5]
    trees=[]
    for key,side,p,t,w,j in parts:
        xyz=np.einsum('ni,nijk,nj->nk',w,(cloth if key=='sleeve' else m)[j],p)
        tree=BVHTree.FromPolygons(xyz.tolist(),t,all_triangles=True)
        trees.append((key+side,tree,xyz,t))
        if key=='sleeve':
            body=tree
            triangles=t
            sleeve=xyz
            rest=p
            free=((j>=296)&(j<392))*w
    # Same continuous mesh. Omit a band on each side of the sewn
    # attachment and check distal sleeves against the central body.
    ids=np.asarray(triangles)
    positions=rest[ids,:3]
    body_ids=ids[(positions[:,:,1].min(1)>1.14)&(np.abs(positions[:,:,0]+.012).max(1)<.134)]
    pocket_ids=ids[positions[:,:,1].max(1)<1.06]
    shell=BVHTree.FromPolygons(sleeve.tolist(),body_ids.tolist(),all_triangles=True)
    distal=BVHTree.FromPolygons(sleeve.tolist(),pocket_ids.tolist(),all_triangles=True)
    print('BOUNDS',lod,frame,len(shell.overlap(distal)))
    for key,tree,xyz,t in trees:
        if key not in ('armL','armR','skirt','weapon','hips'): continue
        for i,k in body.overlap(tree):
            region='free' if free[triangles[i]].sum()>1.5 else 'fitted'
            if rest[triangles[i],1].mean()>1.15: region='shoulder'
            point=crossing(list(map(Vector,sleeve[triangles[i]])),list(map(Vector,xyz[t[k]])))
            if point is None: continue
            directions=[]
            for label,v in zip('FBLR',[(0,0,1),(0,0,-1),(1,0,0),(-1,0,0)]):
                direction=Vector(v)
                if all(other.ray_cast(point+direction, -direction, .9998)[0] is None
                       for _,other,_,_ in trees):
                    directions.append(label)
            print('SIGHT',lod,frame,key,region,''.join(directions) or '-')


LABELS.update({'crossed collar':'collar','undercollar':'under','Obi':'obi','sash ends':'tie'})
path=Path(sys.argv[-1])
for lod in ['Traveler','TravelFar']:
    parts=list(pieces(ROOT/'avatar'/(lod+'.glb'),True,True,True,True,5 if "--shell" in sys.argv else 4 if "--bell" in sys.argv else 3 if "--ring" in sys.argv else 2 if "--bag" in sys.argv else "--gusset" in sys.argv))
    for line in path.open():
        if line.startswith('POSE '):
            _,frame,m=line.split(' ',2)
            matrices=np.asarray(json.loads(m))
            assert (len(matrices) in (744,761))==("--ring" in sys.argv)
            assert (len(matrices)==793)==("--bell" in sys.argv)
            assert (len(matrices)==1063)==("--shell" in sys.argv)
            assert (len(matrices)==719)==("--bag" in sys.argv)
            assert (len(matrices)==563)==("--gusset" in sys.argv)
            inspect(parts,matrices,lod,frame)
