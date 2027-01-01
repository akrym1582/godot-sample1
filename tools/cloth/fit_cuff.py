"""Recut the projected cuff section before rebuilding the pocket metric."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

WRISTS = np.array([[.284681,.96218,.147732],[-.299848,.94814,-.004055]])
SHOULDERS = np.array([[.137,1.406,.002],[-.150,1.414,-.017]])
ELBOWS = np.array([[.193199,1.188759,.047627],[-.202554,1.191456,-.036595]])


def unit(x):
    return x / np.linalg.norm(x)


def edges_for(faces):
    return np.unique(np.sort(np.vstack([faces[:, [i, i-1]] for i in range(3)]),axis=1),axis=0)


def line_length(points, loop):
    return np.linalg.norm(points[loop]-points[np.roll(loop,1)],axis=1).sum()


def hinge_lengths(points, dressed, faces):
    neighbors = {}
    for face in faces:
        for a,b,v in (np.roll(face,-i) for i in range(3)):
            key = tuple(sorted((a,b)))
            if key not in neighbors:
                neighbors[key] = v
                continue
            w = neighbors[key]
            def components(mesh, i):
                axis = unit(mesh[b]-mesh[a])
                delta = mesh[i]-mesh[a]
                along = delta @ axis
                across = delta - axis*along
                return along,np.linalg.norm(across),unit(across)
            z,ra,_ = components(points,v)
            h,rb,_ = components(points,w)
            cosine = components(dressed,v)[2]@components(dressed,w)[2]
            chord = np.sqrt((z-h)**2+ra**2+rb**2+2*ra*rb*(1-np.clip(cosine,-1,1)))
            yield round(float(min(chord,np.linalg.norm(dressed[v]-dressed[w]))),8)


def smooth(lower, upper, x):
    q=np.clip((x-lower)/(upper-lower),0,1)
    return q*q*(3-2*q)


def fit(panel, side, fraction, upper_inset, crown_inset):
    cut = panel["cut"]
    metric = cut["metric"]
    folded = np.array(panel["rest"],dtype=float)
    display_bind = folded+np.array(cut["offset"])
    material = np.array(metric["material"])
    faces = np.array(panel["triangles"]).reshape((-1,3))
    loop = list(dict.fromkeys(i for i in panel["rings"][-1] if panel["cuff"][i]))
    zones = np.zeros(len(folded))
    zones[loop] = 1.
    # Leave the longitudinal return seam, hem and root intact. Blend the
    # facing into the previous ring, only next to the opening.
    for node in set(panel["rings"][-2])-{ -1 }:
        if node in loop:
            continue
        if np.min(np.linalg.norm(folded[loop]-folded[node],axis=1))<.069:
            zones[node]=.26
    axis = unit(ELBOWS[side]-WRISTS[side])
    pivot = WRISTS[side]
    def reshape(points):
        relative = points - pivot
        radial = relative - np.outer(relative@axis,axis)
        return points - radial*(zones*fraction)[:,None]
    dressed = reshape(display_bind)
    new_folded = reshape(folded)
    # Tailor the transverse facing on the original material spread. The
    # long axis of the sleeve is untouched, and the original seam IDs
    # and target attachments remain shared.
    center = material[loop].mean(0)
    progression = unit(center-material[np.asarray(panel["pin_sites"])>=0].mean(0))
    raw = material-center
    radial = raw - np.outer(raw@progression,progression)
    edited = material - radial*(zones*fraction)[:,None]
    # Local upper ease. Only the upper/middle of the first five
    # transverse loops is taken in. Relax smoothly into the elbow and
    # free fold. Skip every fixed seam and the entire wrist facing.
    shoulder = SHOULDERS[side]
    upper = unit(ELBOWS[side]-shoulder)
    step = (folded-shoulder) @ upper
    section = step / np.linalg.norm(ELBOWS[side]-shoulder)
    delta = folded-shoulder - np.outer(step,upper)
    radius = np.linalg.norm(delta,axis=1)
    weight = smooth(.16,.42,section)*(1.-smooth(.65,.92,section))
    weight *= smooth(.048,.068,radius)*(1.-smooth(.104,.165,radius))
    weight *= smooth(1.045,1.17,folded[:,1])
    weight[(zones>0) | (np.asarray(panel["pin_sites"])>=0)] = 0.
    shift = -delta*(upper_inset*weight/np.maximum(radius,.00001))[:,None]
    new_folded += shift
    dressed += shift
    # Transfer the same relative ease into the material, compressed in
    # the sleeve's transverse direction with its longitudinal length.
    material_shoulder = material[np.asarray(panel["pin_sites"])>=0].mean(0)
    direction = unit(center-material_shoulder)
    m_radius = material-material_shoulder-np.outer((material-material_shoulder)@direction,direction)
    m_norm = np.linalg.norm(m_radius,axis=1)
    edited -= m_radius*(upper_inset*weight/np.maximum(m_norm,.045))[:,None]
    if crown_inset:
        # Take ease out of the marked sleeve mountain between the shoulder
        # attachment and elbow. The lower bag and wrist facing keep their cut.
        crown_weight = np.zeros(len(folded))
        longitudinal = [0., .48, 1., 1., .58, .18, 0., 0., 0.]
        for row, tension in zip(panel["rings"], longitudinal):
            for column, node in enumerate(row):
                if node>=0:
                    band = 1.-smooth(0,7,abs(column-10))
                    crown_weight[node] = max(crown_weight[node],tension*band)
        crown_weight[(zones>0) | (np.asarray(panel["pin_sites"])>=0)] = 0.
        axial = (dressed-shoulder) @ upper
        current = dressed-shoulder-np.outer(axial,upper)
        radius = np.linalg.norm(current,axis=1)
        amount = np.minimum(crown_inset*crown_weight,np.maximum(0.,radius-.044))
        shift = -current*(amount/np.maximum(radius,.00001))[:,None]
        new_folded += shift
        dressed += shift
        edited -= m_radius*(amount/np.maximum(m_norm,.045))[:,None]

    es = edges_for(faces)
    lengths = np.linalg.norm(edited[es[:,0]]-edited[es[:,1]],axis=1)
    graph = coo_matrix((lengths,es.T),shape=(len(edited),len(edited))).tocsr()
    fixed = np.r_[np.flatnonzero(np.asarray(panel["pin_sites"])>=0),cut["crown"]]
    distances = dijkstra(graph,directed=False,indices=fixed)
    assert np.all(np.isfinite(distances))
    area = np.linalg.norm(np.cross(edited[faces[:,1]]-edited[faces[:,0]],
                                  edited[faces[:,2]]-edited[faces[:,0]]),axis=1)*.5
    assert area.min()>0.
    lumped = np.bincount(faces.ravel(),np.repeat(area/3,3))
    reach = distances.argmin(axis=0)
    metric.update(
        material=edited.round(8).tolist(),area=area.round(10).tolist(),
        mobility=(lumped.mean()/lumped).round(8).tolist(),
        hinges=list(hinge_lengths(edited,dressed,faces)),
        reach=[[int(fixed[i]),round(float(distances[i,j]),7)] for j,i in enumerate(reach)]
    )
    roots = dict(enumerate(fixed))
    row_for = {value:key for key,value in roots.items()}
    for opening, routes in metric["routes"]:
        for route in routes:
            # Do not remove the original shorter high-resolution limit.
            route[1]=min(route[1],round(float(distances[row_for[route[0]],opening]),7))
    for sample in metric["supports"]:
        xyz = np.array(sample[1:])
        delta = xyz-pivot
        xyz -= (delta-axis*(delta@axis))*fraction
        sample[1:] = xyz.round(8).tolist()
    for edge in panel["separation"]:
        i,j=edge[:2]
        delta=np.linalg.norm(dressed[i]-dressed[j])-np.linalg.norm(display_bind[i]-display_bind[j])
        edge[2]=round(max(.001,edge[2]+delta),8)
    panel["rest"] = new_folded.round(8).tolist()
    cut["offset"] = (dressed-new_folded).round(8).tolist()
    cut["transfer_reference"] = display_bind.round(8).tolist()
    print("sleeve",side,"rim sites",len(loop),
          "material perimeter mm",round(1000*line_length(material,loop),2),"->",round(1000*line_length(edited,loop),2),
          "dressed perimeter mm",round(1000*line_length(display_bind,loop),2),"->",round(1000*line_length(dressed,loop),2),
          "area m2",round(float(area.sum()),5))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("destination",type=Path)
    parser.add_argument("--take-in",type=float,required=True)
    parser.add_argument("--upper-inset-mm",type=float,default=0.)
    parser.add_argument("--crown-inset-mm",type=float,default=0.)
    args=parser.parse_args()
    if not 0.<args.take_in<=.12:
        parser.error("Take-in must be a fraction between 0 and .12.")
    if not 0.<=args.upper_inset_mm<=15.:
        parser.error("Use a local upper inset between 0 and 15 mm.")
    if not 0.<=args.crown_inset_mm<=20.:
        parser.error("Use a crown inset between 0 and 20 mm.")
    data=json.loads(args.source.read_text())
    for side,panel in enumerate(data["panels"]):
        fit(panel,side,args.take_in,args.upper_inset_mm*.001,args.crown_inset_mm*.001)
    data["cut_revision"]={"method":"cuff-facing-local-v1","take_in":args.take_in,"upper_inset_mm":args.upper_inset_mm}
    if args.crown_inset_mm:
        data["cut_revision"]["crown_inset_mm"] = args.crown_inset_mm
    args.destination.write_text(json.dumps(data,separators=(",",":"))+"\n")


if __name__=="__main__":
    main()
