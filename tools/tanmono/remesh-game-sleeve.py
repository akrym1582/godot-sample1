"""Replace both game sleeves with flat-cut panels welded to the bodice mid-surface."""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix, diags
from scipy.sparse.csgraph import connected_components, dijkstra
from scipy.sparse.linalg import splu

sys.path.insert(0, str(Path(__file__).resolve().parent))
from drape import operators, surface, unit
from importlib import import_module

previous = import_module("sew-game-sleeve")
SIDES = ("Left", "Right")


def attachment_paths(xyz, faces, marks):
    pairs = np.sort(faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1)
    edges, inverse, counts = np.unique(pairs, axis=0, return_inverse=True, return_counts=True)
    if np.any(counts > 2):
        raise ValueError("Non-manifold bodice mid-surface.")
    openings = np.unique(edges[counts == 1])
    middle_x = xyz[edges, 0].mean(axis=1)
    edge_length = np.linalg.norm(np.diff(xyz[edges], axis=1)[:, 0], axis=1)
    paths, cut = {}, set()
    for idx, side in enumerate(SIDES):
        marked = np.flatnonzero(marks[idx] > .5)
        ends = marked[np.isin(marked, openings)]
        if len(ends) != 2:
            raise ValueError(f"{side}: expected two marked endpoints at the opening.")
        ends = ends[np.argsort(xyz[ends, 1])]
        center = np.median(xyz[marked, 0])
        shoulder = np.flatnonzero((abs(xyz[:, 0]-center) < .006) & (xyz[:, 2] > 1.42))
        crest = shoulder[xyz[shoulder, 2].argmax()]
        eligible = ~np.isin(edges, openings[~np.isin(openings, ends)]).any(axis=1)
        # Restrict the route to the vicinity of the marked sewing line.
        cost = edge_length * (1 + ((middle_x-center)/.006)**2)
        graph = coo_matrix((cost[eligible], edges[eligible].T), shape=(len(xyz),)*2)
        _, predecessor = dijkstra(graph.tocsr(), directed=False, indices=crest, return_predecessors=True)
        halves = []
        for endpoint in ends:
            line = [endpoint]
            while line[-1] != crest:
                parent = predecessor[line[-1]]
                if parent < 0:
                    raise ValueError(f"{side}: disconnected sleeve attachment.")
                line.append(parent)
            halves.append(line[::-1])
        line = halves[0][::-1] + halves[1][1:]
        if len(set(line)) != len(line):
            raise ValueError(f"{side}: the sewing curve doubles back.")
        cut.update(tuple(sorted(pair)) for pair in zip(line, line[1:]))
        paths[side] = halves

    incidences = np.argsort(inverse, kind="stable")
    starts = np.r_[0, np.cumsum(counts[:-1])]
    links = np.flatnonzero(counts == 2)
    links = links[[tuple(edges[i]) not in cut for i in links]]
    joins = (incidences[starts[links]]//3, incidences[starts[links]+1]//3)
    graph = coo_matrix((np.ones(len(links)), joins), shape=(len(faces),)*2)
    count, component = connected_components(graph, directed=False)
    if count != 3:
        raise ValueError("Cutting both seams must separate two sleeves and one bodice.")
    body = component[np.argmin(abs(xyz[faces, 0]).max(axis=1))]
    for side, halves in paths.items():
        for line in halves:
            for a, b in zip(line, line[1:]):
                if np.count_nonzero(np.isin(faces[component == body], [a, b]).sum(axis=1) == 2) != 1:
                    raise ValueError(f"{side}: attachment does not border the retained bodice.")
    return paths, faces[component == body]


def seam_mapping(rest, halves):
    """Choose five existing fabric edges per half as coarse seam divisions."""
    stations, lengths, subdivisions = {}, {}, {}
    for sign, ids in zip((1, -1), halves):
        arcs = np.r_[0., np.cumsum(np.linalg.norm(np.diff(rest[ids], axis=0), axis=1))]
        breaks = [int(np.argmin(abs(arcs - value))) for value in np.linspace(0, arcs[-1], 6)]
        if len(set(breaks)) != len(breaks):
            raise ValueError("Sleeve seam cannot be resolved into five segments.")
        for step, j in enumerate(breaks):
            stations[sign*step] = ids[j]
            lengths[sign*step] = arcs[j]
        for step, (start, end) in enumerate(zip(breaks, breaks[1:])):
            subdivisions[sign*step, sign*(step+1)] = (
                ids[start:end+1], (arcs[start:end+1]-arcs[start])/(arcs[end]-arcs[start]))
    return stations, lengths, subdivisions


def shorten_attachments(rest, paths, size=.210):
    """Leave the lower edge open as the bodice side of the underarm vent."""
    shortened = {}
    vents = {}
    for side, halves in paths.items():
        shortened[side], vents[side] = [], []
        for line in halves:
            arcs = np.r_[0., np.cumsum(np.linalg.norm(np.diff(rest[line],axis=0),axis=1))]
            endpoint = int(np.argmin(abs(arcs-size)))
            shortened[side].append(line[:endpoint+1])
            vents[side].append(line[endpoint:])
    return shortened, vents


def wrap_seed(pattern, grid, previous_fit, chain, posed_body, stations,
              arm_xyz, arm_faces, skirt_xyz, skirt_faces, left):
    """Place both sleeve halves on opposite sides of the measured arm first."""
    from mathutils.bvhtree import BVHTree

    arm = BVHTree.FromPolygons(arm_xyz.tolist(),arm_faces.tolist(),all_triangles=True)
    skirt = BVHTree.FromPolygons(skirt_xyz.tolist(),skirt_faces.tolist(),all_triangles=True)
    shoulder, elbow, wrist = chain
    left_sign = 1. if left else -1.
    across = np.array([left_sign,0.,0.])
    upper, lower = unit(elbow-shoulder), unit(wrist-elbow)
    lengths = np.linalg.norm(np.diff(chain,axis=0),axis=1)
    flat = np.asarray(pattern["mm"])
    bind = np.asarray(pattern["bind"])
    targets = np.zeros_like(previous_fit)
    counts = np.zeros(len(targets))
    for i,(_,col,row) in enumerate(grid):
        along = col/8.
        distance = along*sum(lengths)
        axis, center = (upper, shoulder+upper*distance) if distance < lengths[0] else (
            lower, elbow+lower*(distance-lengths[0]))
        lateral = unit(across-axis*(axis@across))
        anterior = unit(np.cross(axis,lateral))*left_sign
        angle = np.interp(abs(row),[0,1,2,3,4,5],[0,35,76,115,147,161])*np.pi/180.
        outward = lateral*np.cos(angle)+np.sign(row)*anterior*np.sin(angle)
        hit,_,_,_ = arm.ray_cast((center+outward*.135).tolist(),(-outward).tolist(),.145)
        clearance = .009 if col in (1,2,3,4) else .007
        radius = .048 if col < 5 else .040
        point = center+outward*(radius+clearance)
        if hit is not None:
            point = np.asarray(hit)+outward*clearance
        # At the cuff retain the pre-existing hand passage. Lead the two
        # panels around the upper arm before letting fabric hang vertically.
        if abs(row) <= 5:
            guide = np.interp(col,[0,1,2,3,5,7,8],[0.,.72,.94,.9,.76,.50,.15])
            if col==0:
                guide = 0.
            point = guide*point+(1.-guide)*previous_fit[bind[i]]
            if col==0:
                point = posed_body[stations[row]]
        else:
            available = (abs(flat[i,1]-588)-abs(flat[np.flatnonzero(
                (grid[:,1]==col)&(grid[:,2]==(5 if row>0 else -5)))[0],1]-588))*.001
            point[2] -= available*.84
            # The widest section of the pouch clears the pleats laterally.
            # Turn the two panels toward the bottom seam without making an
            # inward fold at the hip.
            taper = min(1., max(0.,available/.12))
            point[0] += left_sign*.045*taper
            point[1] += np.sign(row)*.018*np.sin(np.pi*min(1.,available/.378))
            if .65 < point[2] < 1.15:
                if abs(point[0])<.34:
                    ray_start = point.copy()
                    ray_start[0] = left_sign*.38
                    hit,_,_,_ = skirt.ray_cast(ray_start.tolist(),(-across).tolist(),.38)
                    if hit is not None:
                        point[0] = left_sign*max(abs(point[0]),abs(hit.x)+.015)
        targets[bind[i]] += point
        counts[bind[i]] += 1
    return targets/counts[:,None]


def redraft(pattern, grid, lengths):
    flat = pattern["mm"].copy()
    for i, (_, col, row) in enumerate(grid):
        # Lay out the longer sleeve attachment in 2D first, then taper its
        # addition away before the forearm. Preserve the wrist and the hem.
        if row == 0 or col >= 4:
            continue
        sign = np.sign(row)
        station = sign*min(abs(row), 5)
        takeup = lengths[station]*1000 - 42*abs(station)
        decay = 1. if abs(row) <= 5 else (10-abs(row))/5
        flat[i, 1] += sign*takeup*decay*[1., .59, .29, .10][col]
    for idx, (_, col, row) in enumerate(grid):
        if col == 0 and abs(row) <= 5:
            if abs(flat[idx, 1] - (588 + np.sign(row)*lengths[row]*1000)) > 1e-7:
                raise ValueError("Material seam and rest bodice arc disagree.")
    pattern["mm"] = flat


def exact_surface(vertices, faces, radial=False):
    from mathutils.bvhtree import BVHTree

    tree = BVHTree.FromPolygons(vertices.tolist(), faces.tolist(), all_triangles=True)

    def validate(points):
        normals = np.zeros_like(points)
        depth = np.full(len(points), np.inf)
        for i, point in enumerate(points):
            contact, normal, _, distance = tree.find_nearest(point.tolist(), .072)
            if contact is None:
                continue
            direction = np.asarray(normal)
            if radial and direction[:2] @ np.asarray(contact)[:2] < 0.:
                direction = -direction
            normals[i] = direction
            depth[i] = (point-np.asarray(contact)) @ direction
        return depth, normals

    return validate


def face_samples(faces):
    # Sample triangle interiors and edge midpoints as well as vertices.
    # A large panel can intersect the arm even with all vertices outside.
    samples = np.array([[1/3,1/3,1/3], [.50,.50,0.], [.50,0.,.50], [0.,.50,.50]])
    tris = np.asarray([[q[0],q[1],q[2]] for q in faces] +
                      [[q[0],q[2],q[3]] for q in faces])
    return np.repeat(tris,len(samples),axis=0), np.tile(samples,(len(tris),1))


def clear_faces(x, tris, coeff, free, body, skirt):
    locations = (x[tris]*coeff[:,:,None]).sum(axis=1)
    bdepth, bnormal = body(locations)
    sdepth, snormal = skirt(locations)
    active = abs(sdepth)<.036
    correction = bnormal*np.clip(.003-bdepth,0.,.016)[:,None]
    correction += snormal*np.where(active,np.clip(.004-sdepth,0.,.013),0.)[:,None]
    weights = coeff * np.isin(tris,free)
    area = (weights**2).sum(axis=1)
    active_rows = (area>0) & (np.linalg.norm(correction,axis=1)>0)
    delta = np.zeros_like(x)
    divisor = np.zeros(len(x))
    for slot in range(3):
        rows = active_rows & (weights[:,slot]>0)
        factor = weights[rows,slot] / area[rows]
        np.add.at(delta, tris[rows,slot], correction[rows]*factor[:,None])
        np.add.at(divisor, tris[rows,slot], 1.)
    x[free] += .85*delta[free]/np.maximum(divisor[free,None],1.)


def fit(pattern, grid, posed, body, skirt, stations, previous_fit, fine_contacts, wrapped):
    ids = np.asarray(pattern["bind"])
    fixed_nodes = {ids[i]: stations[row] for i, (_, col, row) in enumerate(grid)
                   if col == 0 and abs(row) <= 5}
    fixed = np.array(sorted(fixed_nodes))
    free = np.setdiff1d(np.arange(ids.max()+1), fixed)
    # Preserve the approved silhouette as the starting drape. Resample the
    # shoulder against the new sewn boundary and keep the pouch free.
    targets = previous_fit.copy()
    targets[fixed] = posed[[fixed_nodes[k] for k in fixed]]
    pins = np.full(len(targets), .02)
    for i, (_, col, row) in enumerate(grid):
        if col >= 2 and abs(row) <= 5:
            pins[ids[i]] = .07 if wrapped else .16
        if abs(row) > 5:
            pins[ids[i]] = .014 if wrapped else .004
    A, B, edges = operators(pattern)
    weight = A.T @ diags(edges[:, 3])
    lengths = edges[:, 2:3]*.001
    # Mild downward loading, away from the seam and cuff.
    load = np.zeros_like(targets)
    for i, (_, col, row) in enumerate(grid):
        if abs(row) > 5:
            load[ids[i], 2] = -.0007 * np.clip((abs(row)-5)/4, 0, 1)
    H = (weight @ A + .025 * B.T @ B).tocsc()
    H_free = H[free][:, free]
    locked = H[free][:, fixed] @ targets[fixed]
    x = targets.copy()
    if fine_contacts:
        sample_ids, coeff = face_samples(ids[np.asarray(pattern["faces"])])
    for inertia in (.15, .07, .035, .02):
        solve = splu((H_free + diags(pins[free]+inertia)).tocsc())
        for step in range(55):
            rhs = weight @ (unit(A@x)*lengths) + pins[:,None]*targets + inertia*x + load
            n = solve.solve(rhs[free]-locked)
            depth, normals = body(n)
            n += normals * np.clip(.0025-depth, 0., .008)[:,None]
            depth, normals = skirt(n)
            close = (abs(depth)<.035) & (n[:,2]<1.15)
            n += normals * np.where(close, np.clip(.005-depth, 0., .010), 0.)[:,None]
            x[free] = n
            if fine_contacts and step % 3 == 0:
                clear_faces(x, sample_ids, coeff, free, body, skirt)
    ratios = np.linalg.norm(A@x, axis=1)/lengths[:,0]
    return x, np.percentile(ratios,[50,95,100]).tolist()


def weld_chart(pattern, grid, raw_ids, subdivisions, positions, body_size, offset):
    """Share every boundary vertex with the game bodice, including fine arc sites."""
    flat = pattern["mm"]*.001
    bind = np.asarray(pattern["bind"])
    grid_ids = {(col,row):i for i, (_, col, row) in enumerate(grid)}
    global_ids = {bind[grid_ids[0,r]]: idx for r, idx in raw_ids.items()}
    extra = []
    for i, xyz in enumerate(positions):
        if i not in global_ids:
            global_ids[i] = body_size+offset+len(extra)
            extra.append(xyz)
    stitched, uv = [], []
    for quad in pattern["faces"]:
        polygon = []
        material = []
        for a, b in zip(quad, quad[1:]+quad[:1]):
            polygon.append(global_ids[bind[a]])
            material.append(flat[a])
            _, ca, ra = grid[a]
            _, cb, rb = grid[b]
            if ca != 0 or cb != 0 or max(abs(ra),abs(rb)) > 5:
                continue
            if (ra,rb) in subdivisions:
                fine, alpha = subdivisions[ra,rb]
            else:
                fine, alpha = subdivisions[rb,ra]
                fine, alpha = fine[::-1], 1-alpha[::-1]
            polygon.extend(fine[1:-1])
            material.extend(flat[a] + alpha[1:-1,None]*(flat[b]-flat[a]))
        # Fan from opposite sleeve column, not from the multiply split seam.
        origin = next(i for i, idx in enumerate(polygon) if idx>=body_size)
        polygon = polygon[origin:]+polygon[:origin]
        material = material[origin:]+material[:origin]
        for i in range(1,len(polygon)-1):
            stitched.append([polygon[k] for k in (0,i,i+1)])
            uv.append([material[k] for k in (0,i,i+1)])
    return extra, stitched, uv


def run(stage, marks_file, fine_contacts, use_game_skin, wrapped):
    poses = np.load(stage/"poses.npz")
    old = np.load(stage/"game-fits.npz")
    recipe = json.loads((stage/"sleeve-pattern.json").read_text())
    spans = json.loads((stage/"spans/Traveler.glb.json").read_text())
    marks = np.load(marks_file)
    part = "Kosode  /  folded shoulders"
    _, skip, size = spans[part]
    n = len(marks["points"])
    data, report = {}, {}
    rest = poses["Silk_stand"][skip:skip+n]
    expected = marks["thick"][:n][:, [0,2,1]] * [1,-1,1]
    if size != n*2 or not np.allclose(rest, expected, atol=.000003):
        raise ValueError("Expected the original Solidify front surface and exact artist IDs.")
    paths, body_faces = attachment_paths(rest, marks["faces"], marks["mask"])
    if wrapped:
        paths, vents = shorten_attachments(rest, paths)
        for side in SIDES:
            data[side+"_vent_edges"] = [(a,b) for line in vents[side] for a,b in zip(line,line[1:])]
    data["body_faces"] = body_faces
    skirt_start = spans["Hakama  /  knife pleats"][1]
    skirt_end = skirt_start + spans["Hakama  /  knife pleats"][2]
    faces = poses["Silk_faces"]
    skirt_faces = faces[np.all((faces>=skirt_start)&(faces<skirt_end), axis=1)]-skirt_start
    for side in SIDES:
        pattern, grid = previous.isolate(recipe,"Sode"+side[0])
        stations, lengths, subs = seam_mapping(rest, paths[side])
        redraft(pattern, grid, lengths)
        seam_edges = {tuple(sorted(pair)) for line in paths[side] for pair in zip(line,line[1:])}
        report[side] = {"body_attachment_vertices":len(seam_edges)+1,
                        "flat_attachment_mm":1000*(lengths[5]+lengths[-5]),
                        "strain":{}, "seam_mm_by_pose":{}}
        _, skin_start, skin_count = spans["Arms  /  "+side[0]]
        skin_tris = poses["Skin_faces"]
        arm_tris = skin_tris[np.all((skin_tris>=skin_start)&(skin_tris<skin_start+skin_count),axis=1)]-skin_start
        for pose in ("stand","bend"):
            silk = poses["Silk_"+pose]
            xyz = silk[skip:skip+n]
            obstacles = exact_surface if fine_contacts else surface
            body = obstacles(poses["form_"+pose], poses["form_faces"])
            if use_game_skin:
                form_contact = body
                skin_contact = exact_surface(poses["Skin_"+pose][skin_start:skin_start+skin_count], arm_tris)

                def body(points):
                    depth, normals = form_contact(points)
                    arm_depth, arm_normals = skin_contact(points)
                    # The visual arm and fitting form are separate surfaces.
                    # Only correct near the skin, since open arm boundaries
                    # have no meaningful signed distance far from the arm.
                    active = (abs(arm_depth)<.019) & (arm_depth<depth)
                    depth[active] = arm_depth[active]
                    normals[active] = arm_normals[active]
                    return depth, normals

            skirt = (exact_surface(silk[skirt_start:skirt_end], skirt_faces, radial=True) if fine_contacts
                     else surface(silk[skirt_start:skirt_end], skirt_faces))
            seed = old[f"{pose}_{side}_xyz"]
            if wrapped:
                seed = wrap_seed(pattern, grid, seed, poses[side+"_"+pose], xyz, stations,
                                 poses["Skin_"+pose][skin_start:skin_start+skin_count], arm_tris,
                                 silk[skirt_start:skirt_end],skirt_faces,side=="Left")
            fit_xyz, ratios = fit(pattern, grid, xyz, body, skirt, stations, seed, fine_contacts, wrapped)
            extra, stitched, uv = weld_chart(pattern,grid,stations,subs,fit_xyz,n,
                                             len(data.get(f"{pose}_Left_xyz",[])) if side=="Right" else 0)
            if pose == "stand":
                data[side+"_faces"] = stitched
                data[side+"_uv_m"] = uv
                data[side+"_draft_mm"] = pattern["mm"]
                data[side+"_draft_faces"] = pattern["faces"]
                data[side+"_draft_grid"] = grid[:,1:].astype(int)
                sleeve_edges = np.sort(np.array(stitched)[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1)
                unique_edges, frequency = np.unique(sleeve_edges,axis=0,return_counts=True)
                boundary = set(map(tuple,unique_edges[frequency==1]))
                if not seam_edges <= boundary or frequency.max()!=2:
                    raise ValueError(f"{side}: sleeve faces do not share a manifold attachment.")
                data[side+"_seam_edges"] = sorted(seam_edges)
            data[f"{pose}_{side}_xyz"] = extra
            report[side]["strain"][pose] = ratios
            report[side]["seam_mm_by_pose"][pose] = 1000*sum(np.linalg.norm(xyz[a]-xyz[b]) for a,b in seam_edges)
    data["kosode_span"] = [skip, size]
    np.savez_compressed(stage/"remeshed-sleeves.npz", **data)
    (stage/"sewn-material.json").write_text(json.dumps(report, indent=2)+"\n")
    print(json.dumps(report))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    parser.add_argument("marks", type=Path)
    parser.add_argument("--face-contact", action="store_true", help="Use Blender BVH and interior samples.")
    parser.add_argument("--game-skin", action="store_true", help="Also test contact on the visible arm.")
    parser.add_argument("--shorter-attachment", action="store_true", help="Sew only the upper 210 mm per half.")
    argv = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else None
    args = parser.parse_args(argv)
    if (args.game_skin or args.shorter_attachment) and not args.face_contact:
        parser.error("Arm and shorter-attachment fits require --face-contact.")
    run(args.stage, args.marks, args.face_contact, args.game_skin, args.shorter_attachment)
