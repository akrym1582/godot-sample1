"""Compare the new flat cut on the original, continuously sewn game surfaces."""
import json
from pathlib import Path
import re
import sys

from mathutils.bvhtree import BVHTree
import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parent))
from cut import cut


def smooth(lo,hi,x):
    t=np.clip((x-lo)/(hi-lo),0.,1.)
    return t*t*(3.-2.*t)


def measures(recipe):
    base=cut(.07)
    a=np.asarray(base["mm"])
    b=np.asarray(recipe["mm"])
    ids={tuple(row):i for i,row in enumerate(base["grid"])}
    return np.array([[abs(a[ids["SodeL",x,y],1]-588.)-abs(b[ids["SodeL",x,y],1]-588.)
                      for y in range(11)] for x in range(9)])*.001


def mesh_topology(data, bag):
    ranges=Path("avatar/wrap_pattern.gd").read_text().split("const NEAR := [",1)[1].split("const FAR",1)[0]
    subset=np.concatenate([np.arange(int(a),int(b)) for a,b in re.findall(r"\[(\d+),(\d+),[A-Z_]+\]",ranges)])
    pairs=np.asarray(bag["near"],dtype=int)
    a,b=subset[pairs[:,:2]].T
    faces=data["Silk_faces"]
    keep=np.zeros(len(data["Silk_stand"]),dtype=bool)
    keep[a]=keep[b]=True
    membership=keep[faces]
    # Keep every original garment triangle. A pair touching a mixed
    # body/sleeve triangle lies on the dense shared join and stays put.
    shared=np.unique(faces[np.any(membership,axis=1)&~np.all(membership,axis=1)])
    hold=np.isin(a,shared)|np.isin(b,shared)
    joints=pairs[:,2:10]
    coeff=pairs[:,10:18]/65535.
    return a,b,joints,coeff,hold,faces[np.all(membership,axis=1)]


def smooth_changes(bag, coeff, joints, hold, material, pairs_xyz, data, pose):
    adjustment=np.zeros(330)
    for side,panel in enumerate(bag["panels"]):
        for row,ring in enumerate(panel["rings"]):
            for column,node in enumerate(ring):
                if node<0 or panel["pin_sites"][node]>=0 or panel["cuff"][node]:
                    continue
                distance=abs(column-10)
                index=min(10,int(round(distance*.86)))
                # Use the chart's remaining cross-grain take-up after
                # restoring the measured elbow reserve. Fade it into the
                # supported seam and omit the inner hanging fabric.
                amount=max(0.,material[row,index])
                crown=1.-smooth(2.2,6.4,distance)
                ends=smooth(0.,2.3,row)*(1.-smooth(6.4,8.,row))
                adjustment[side*165+node]=max(adjustment[side*165+node],amount*crown*ends)
    amount=np.sum(adjustment[joints]*coeff,axis=1)
    delta=np.zeros_like(pairs_xyz)
    for i,side in enumerate(("Left","Right")):
        sign=1 if i==0 else -1
        shoulder,elbow,wrist=data[side+"_"+pose]
        pick=joints[:,0]//165==i
        relevant=pairs_xyz[pick]
        u=(elbow-shoulder)/np.linalg.norm(elbow-shoulder)
        v=(wrist-elbow)/np.linalg.norm(wrist-elbow)
        upper=np.clip((relevant-shoulder)@u,0,np.linalg.norm(elbow-shoulder))
        lower=np.clip((relevant-elbow)@v,0,np.linalg.norm(wrist-elbow))
        roots=shoulder+upper[:,None]*u
        ends=elbow+lower[:,None]*v
        below=np.linalg.norm(relevant-ends,axis=1)<np.linalg.norm(relevant-roots,axis=1)
        origin=np.where(below[:,None],ends,roots)
        clearance=(relevant[:,0]-origin[:,0])*sign
        permitted=np.minimum(amount[pick],np.maximum(0.,clearance-.037))
        delta[pick,0]=-sign*permitted*smooth(.033,.064,clearance)
    delta[hold]=0.
    return delta


def tree(points, triangles):
    return BVHTree.FromPolygons(points.tolist(),triangles.tolist(),all_triangles=True)


def clear_skirt(silk, center, delta, free, range_ids, faces):
    lo,hi=range_ids
    ids=faces[np.all((faces>=lo)&(faces<hi),axis=1)]
    skirt=BVHTree.FromPolygons(silk[lo:hi].tolist(),(ids-lo).tolist(),all_triangles=True)
    # Check only the falling pouch near the back/side of the real hakama.
    # A nearest contact is oriented away from the skirt interior.
    local=center+delta
    for i in np.flatnonzero(free&(local[:,2]<1.03)&(local[:,2]>.66)&(local[:,1]>.045)):
        target,normal,_,distance=skirt.find_nearest(local[i].tolist(),.026)
        if target is None or distance>.026:
            continue
        q=np.asarray(target)
        n=np.asarray(normal)
        guide=np.array([q[0],q[1],0.])
        if n@guide<0:
            n=-n
        separation=(local[i]-q)@n
        correction=min(.012,max(0.,.003-separation))
        delta[i]+=n*correction
    return ids


def main():
    args=sys_args()
    fit=Path(args[0])
    dest=Path(args[1])
    contact_on="--skirt-contact" in args[2:]
    data=np.load(fit/"poses.npz")
    recipe=json.loads((fit/"sleeve-pattern.json").read_text())
    bag=json.loads(Path("art/cloth/pocket-cuff-tailored.json").read_text())
    spans=json.loads((fit/"spans/Traveler.glb.json").read_text())
    a,b,joints,coeff,hold,sleeve_faces=mesh_topology(data,bag)
    _,lo,count=spans["Hakama  /  knife pleats"]
    faces=data["Silk_faces"]
    skirt_faces=faces[np.all((faces>=lo)&(faces<lo+count),axis=1)]
    edges=np.unique(np.sort(np.concatenate((sleeve_faces[:,[0,1]],sleeve_faces[:,[1,2]],sleeve_faces[:,[2,0]])),axis=1),axis=0)
    positions={}
    report={}
    for pose in ("stand","bend"):
        before=data[f"Silk_{pose}"]
        center=(before[a]+before[b])*.5
        delta=smooth_changes(bag,coeff,joints,hold,measures(recipe),center,data,pose)
        if contact_on:
            clear_skirt(before,center,delta,~hold,(lo,lo+count),faces)
        delta[hold]=0
        result=before.copy()
        result[a]+=delta
        result[b]+=delta
        assert np.array_equal(before[a[hold]],result[a[hold]]) and np.array_equal(before[b[hold]],result[b[hold]])
        assert np.max(abs((result[a]-result[b])-(before[a]-before[b])))<1e-6
        form=tree(data["form_"+pose],data["form_faces"])
        skirt=tree(before,skirt_faces)
        stats={}
        for label,shape in (("original",before),("sewn",result)):
            sleeve=tree(shape,sleeve_faces)
            stats[label]={"shell_faces":len({l for l,_ in sleeve.overlap(form)}),
                          "hakama_faces":len({l for l,_ in sleeve.overlap(skirt)})}
        q=np.linalg.norm(before[edges[:,0]]-before[edges[:,1]],axis=1)
        s=np.linalg.norm(result[edges[:,0]]-result[edges[:,1]],axis=1)
        ratio=s[q>.001]/q[q>.001]
        stats.update(shared_pairs=int(hold.sum()), moved_pairs=int(np.sum(np.linalg.norm(delta,axis=1)>.0001)),
                     max_displacement_mm=float(np.linalg.norm(delta,axis=1).max()*1000),
                     edge_p95=float(np.percentile(ratio,95)),edge_max=float(np.max(ratio)))
        report[pose]=stats
        positions[pose]=result
    print(json.dumps(report,indent=2))
    dest.mkdir(parents=True,exist_ok=True)
    (dest/"weld-report.json").write_text(json.dumps(report,indent=2)+"\n")
    np.savez_compressed(dest/"weld-fit.npz",**positions)


def sys_args():
    return sys.argv[sys.argv.index("--")+1:]


if __name__=="__main__":
    main()
