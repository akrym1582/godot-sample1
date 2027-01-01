"""Fit a cut sleeve onto the existing game bodice in two measured poses."""
from pathlib import Path
import argparse
import json
import re

import numpy as np
from scipy.sparse import diags
from scipy.sparse.linalg import splu

from drape import operators, surface, unit


def anchored_chart(material, links, rows, old, seam_ids, chain, left):
    a, elbow, hand = chain
    upper, lower = unit(elbow-a), unit(hand-elbow)
    sign = 1. if left else -1.
    unique = len(set(links))
    goals = np.zeros((unique,3))
    pins = np.zeros(unique)
    seam = old[seam_ids]
    top = seam[seam[:,2].argmax()]
    root_distance = max(-.025, min(.025, float((top-a)@upper)))
    length_a = np.linalg.norm(elbow-a)
    length_b = np.linalg.norm(hand-elbow)
    for idx,(sleeve_coord,(_,col,row)) in enumerate(zip(material,rows)):
        u,v = sleeve_coord
        t=abs(v-588)*.001
        s=1 if row>=0 else -1
        progress = root_distance+(length_a+length_b-root_distance)*u/380.
        if progress<length_a:
            origin = a+upper*progress
            axis = upper
        else:
            origin = elbow+lower*(progress-length_a)
            axis = lower
        outward = np.array([sign,0.,0.])
        up = unit(outward-axis*(axis@outward))
        front = unit(np.cross(axis,up))*sign
        angle = min(np.pi, t/.061)
        radius = .055-.007*(u/380.)
        dy = max(0.,t-.095)
        next_point = origin+radius*(np.cos(angle)*up+s*np.sin(angle)*front)
        next_point += dy*max(0.,1.-(u/380.)**8*np.exp(-max(0.,t-.195)*15.))*np.array([.10*sign,0.,-1.])
        influence = .014 if t<=.11 else .0010
        if col==0 and abs(row)<=5:
            # Fit the sewn edge to the existing shoulder attachment. Sample
            # the authored curve, split into front/back from the shoulder ridge.
            z=top[2]-.20*abs(row)/5
            middle_y=np.median(seam[:,1])
            candidates=seam[(seam[:,1]<=middle_y) if s>0 else (seam[:,1]>=middle_y)]
            if len(candidates)<2:
                candidates=seam
            next_point=top if row==0 else candidates[np.argmin(abs(candidates[:,2]-z))]
            influence=12.
        elif col<=2 and abs(row)<=2:
            # Keep a covered shoulder cap. The old chart began too far
            # down the arm before reaching the first outside station.
            fraction=col/8.
            cap=a+upper*(.38*progress)+up*(.064 if col==1 else .062)
            cap+=s*front*min(.049,t*.75)
            next_point=cap*(1.-fraction)+next_point*fraction
            influence=.48
        elif col==8 and abs(row)<=5:
            # Keep the opening centred on the measured hand while choosing
            # the nearest authored cuff point in the new posed basis.
            next_point=hand+.061*(np.cos(angle)*up+s*np.sin(angle)*front)
            influence=.08
        k=links[idx]
        goals[k]+=next_point*influence
        pins[k]+=influence
    return goals/pins[:,None], pins


def isolate(p,piece):
    ids=np.flatnonzero(np.asarray(p["names"])==piece)
    i={j:k for k,j in enumerate(ids)}
    _, binds=np.unique(np.asarray(p["bind"])[ids],return_inverse=True)
    cut={"mm":np.asarray(p["mm"])[ids],"bind":binds.tolist(),
         "faces":[[i[v] for v in face] for face in p["faces"] if face[0] in i],
         "bends":[[i[v] for v in bend] for bend in p["bends"] if bend[0] in i]}
    return cut,np.asarray(p["grid"],dtype=object)[ids]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage",type=Path)
    parser.add_argument("sewing_marks",type=Path,help="Evaluated artist sleeve pattern from export_sleeve_pattern.py.")
    args=parser.parse_args()
    out=args.stage
    p=json.loads((out/"sleeve-pattern.json").read_text())
    pose=np.load(out/"poses.npz")
    marks=np.load(args.sewing_marks)
    spans=json.loads((out/"spans/Traveler.glb.json").read_text())
    _,offset,count=spans["Kosode  /  folded shoulders"]
    scale=len(marks["points"])
    native=np.stack((marks["thick"][:,0],-marks["thick"][:,2],marks["thick"][:,1]),axis=1)
    if count!=len(native) or not np.allclose(native,pose["Silk_stand"][offset:offset+count],atol=.000003):
        raise ValueError("Seam IDs do not match the locked canonical near mesh.")
    # Convert the D garment's draw subset back to source Silk vertex IDs.
    # This is a preview-only replacement mask; existing game triangles stay untouched.
    text=Path("avatar/wrap_pattern.gd").read_text().split("const NEAR := [",1)[1].split("const FAR",1)[0]
    compact=np.concatenate([np.arange(int(a),int(b)) for a,b in re.findall(r"\[(\d+),(\d+),[A-Z_]+\]",text)])
    bag=json.loads(Path("art/cloth/pocket-cuff-tailored.json").read_text())
    binding=np.asarray(bag["near"],dtype=int)
    replaced=np.isin(pose["Silk_faces"],compact[np.unique(binding[:,:2])])
    keep=replaced.sum(axis=1)<2
    np.save(out/"retain-silk.npy",keep)
    faces=pose["Silk_faces"]
    # Recover the actual cut boundary from the existing Silk topology,
    # then fit the new sewing line to that boundary rather than to the
    # incomplete artist Sodetsuke marker alone.
    def mesh_edges(triangles):
        return np.sort(np.vstack([triangles[:,[0,1]],triangles[:,[1,2]],triangles[:,[2,0]]]),axis=1)
    retained_edges={tuple(e) for e in mesh_edges(faces[keep])}
    removed_edges={tuple(e) for e in mesh_edges(faces[~keep])}
    boundary=np.unique(list(retained_edges & removed_edges))
    combined={}
    for mode in ("stand","bend"):
        body=surface(pose["form_"+mode],pose["form_faces"])
        # Hakama skin forms an obstacle without displacing the garment body.
        silk=pose["Silk_"+mode]
        skirt_start=spans["Hakama  /  knife pleats"][1]
        skirt_end=skirt_start+spans["Hakama  /  knife pleats"][2]
        skirt=pose["Silk_faces"]
        skirt=skirt[np.all((skirt>=skirt_start)&(skirt<skirt_end),axis=1)]-skirt_start
        skirt_plane=surface(silk[skirt_start:skirt_end],skirt)
        for i,side in enumerate(("Left","Right")):
            suffix=side[0]
            pattern,rows=isolate(p,"Sode"+suffix)
            x=pose["Silk_stand"][boundary,0]*(1. if i==0 else -1.)
            z=pose["Silk_stand"][boundary,2]
            shoulder=boundary[(x>.090)&(x<.185)&(z>1.205)]
            if not len(shoulder):
                raise ValueError("Missing the corresponding bodice sleeve boundary.")
            seam_ids=shoulder
            target,pins=anchored_chart(pattern["mm"],pattern["bind"],rows,
                                       silk,seam_ids,pose[side+"_"+mode],i==0)
            A,B,edges=operators(pattern)
            weight=A.T@diags(edges[:,3])
            lengths=edges[:,2:3]*.001
            H=weight@A+.038*B.T@B
            x=target.copy()
            for inertia in (.14,.06,.026,.012):
                solve=splu((H+diags(pins+inertia)).tocsc())
                for _ in range(48):
                    n=solve.solve(weight@(unit(A@x)*lengths)+pins[:,None]*target+inertia*x)
                    depth,norm=body(n)
                    n+=norm*np.clip(.004-depth,0.,.009)[:,None]*(pins<1.)[:,None]
                    depth,norm=skirt_plane(n)
                    candidate=(abs(depth)<.034)&(n[:,2]<1.105)&(pins<1.)
                    n+=norm*np.where(candidate,np.clip(.007-depth,0.,.008),0.)[:,None]
                    x=n
            index=np.asarray(pattern["bind"])
            faces=np.asarray([index[np.asarray(f)] for f in pattern["faces"]])
            ratio=np.linalg.norm(A@x,axis=1)/lengths[:,0]
            print(mode,side,"strains",np.percentile(ratio,[50,95,100]).round(3),flush=True)
            combined[f"{mode}_{side}_xyz"]=x
            combined[f"{side}_faces"]=faces
            combined[f"{side}_material"]=pattern["mm"]
            combined[f"{side}_bind"]=index
            combined[f"{side}_face_ids"]=np.asarray(pattern["faces"])
    np.savez_compressed(out/"game-fits.npz",**combined)


if __name__=="__main__":
    main()
