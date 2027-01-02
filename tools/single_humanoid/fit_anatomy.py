"""Local sculpt and weight transfer for the authoring-only fitting shell."""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.interpolate import PchipInterpolator
from scipy.sparse import csr_matrix


DIGITS = ("Thumb", "Index", "Middle", "Ring", "Little")


def unit(vector):
    return vector / np.linalg.norm(vector)


def hand_frame(joints, side):
    wrist = joints[side + "Hand"]
    line = unit(joints[side + "MiddleProximal"] - wrist)
    radial = joints[side + "IndexProximal"] - joints[side + "LittleProximal"]
    radial = unit(radial - line * line.dot(radial))
    palm = np.cross(line, radial) * (1 if side == "Left" else -1)
    return wrist, line, radial, palm


def smoothstep(value, low, high):
    t = np.clip((value - low) / (high - low), 0., 1.)
    return t*t*(3.-2.*t)


def sculpt_torso(vertices, weights, names, joints):
    z = vertices[:, 2]
    x = vertices[:, 0] - joints["Spine"][0]
    y = vertices[:, 1]
    use = weights[:, [names.index(bone) for bone in
                      ("Hips", "Spine", "Chest", "UpperChest", "Neck",
                       "LeftShoulder", "RightShoulder", "LeftUpperLeg", "RightUpperLeg")]].sum(axis=1)
    # Sculpt the major masses from the side as well as the front. Keep the
    # established shoulder seam and the high hip width as fit landmarks.
    heights = [.82, .90, .98, 1.06, 1.13, 1.21, 1.29, 1.36, 1.43, 1.50, 1.54]
    rib_depth = PchipInterpolator(heights, [0,0,0,0,-.005,-.002,.009,.010,.004,0,0])
    flank = PchipInterpolator(heights, [0,0,.001,.002,-.004,-.003,.002,.002,-.003,0,0])
    back = PchipInterpolator(heights, [0,.004,.007,.005,-.004,-.006,-.001,.003,.003,0,0])
    height = np.clip(z, heights[0], heights[-1])
    torso = use * (1-smoothstep(abs(x), .109, .174))
    front = 1-smoothstep(y, -.041, -.006)
    rear = smoothstep(y, .028, .077)
    vertices[:, 1] += torso * (rear*back(height) - front*rib_depth(height))
    vertices[:, 0] += use * flank(height) * np.sign(x) * smoothstep(abs(x), .036, .108)
    # Round the upper thigh into the pelvis without moving the leg axis.
    for side in ("Left", "Right"):
        joint = joints[side + "UpperLeg"]
        inner = (vertices[:, 0] - joint[0]) * (1 if side == "Left" else -1)
        upper = weights[:, names.index(side+"UpperLeg")]
        transition = smoothstep(z, .79, .905)*(1-smoothstep(z, .975, 1.065))
        vertices[:, 1] += .005 * upper*transition*rear*smoothstep(inner, -.025, .035)


def soften_feet(vertices, weights, names, joints):
    for side in ("Left", "Right"):
        ankle, toe = joints[side+"Foot"], joints[side+"Toes"]
        front = unit(np.array([*(toe-ankle)[:2], 0.]))
        along = (vertices-ankle)@front
        ownership = weights[:, [names.index(side+"Foot"),names.index(side+"Toes")]].sum(axis=1)
        toe_box = smoothstep(along,.085,.141)*(1-smoothstep(vertices[:,2],.051,.09))
        heel = (1-smoothstep(along,-.024,.011))*smoothstep(vertices[:,2],.022,.055)
        # Keep the sole and toe axis. Round the horizontal extremities.
        vertices += (ownership*(.002*heel-.003*toe_box))[:,None]*front


def groups(names, side, prefixes):
    return [i for i, name in enumerate(names)
            if name.startswith(side) and name.removeprefix(side).startswith(prefixes)]


def surface_tree(skin_points, triangles, membership, threshold):
    faces = triangles[membership[triangles].mean(axis=1) > threshold]
    if not len(faces):
        raise ValueError("Missing source hand surface for an anatomical region")
    return faces, BVHTree.FromPolygons(skin_points.tolist(), faces.tolist(), all_triangles=True)


def refine_hands(vertices, fit_weights, names, joints, mesh, skin, skin_points, skin_weights):
    starts = vertices.copy()
    skin.calc_loop_triangles()
    tris = np.array([item.vertices[:] for item in skin.loop_triangles], dtype=int)
    edge = np.array([item.vertices[:] for item in mesh.edges], dtype=int)
    a, b = np.concatenate((edge, edge[:, ::-1])).T
    neighbors = csr_matrix((1/np.bincount(a)[a], (a,b)), shape=(len(vertices),len(vertices)))
    result = {}
    for side in ("Left", "Right"):
        wrist, line, radial, palmar = hand_frame(joints, side)
        lng = (vertices-wrist) @ line
        hand = groups(names, side, ("Hand", *DIGITS))
        forearm = groups(names, side, ("LowerArm",))
        eligible = hand + forearm
        region = fit_weights[:, eligible].sum(axis=1)
        gate = region * smoothstep(lng, -.075, -.018)
        wrist_nodes = np.flatnonzero(gate > .005)
        # Distinguish digits before following the game surface. A nearest
        # finger in Euclidean space is often the adjacent digit in a grip.
        combined = [groups(names, side, (digit,)) for digit in DIGITS]
        digit_membership = np.stack([fit_weights[:, ids].sum(axis=1) for ids in combined], axis=1)
        targets = [surface_tree(skin_points, tris, skin_weights[:, ids].sum(axis=1), .37) for ids in combined]
        palm_target = surface_tree(skin_points, tris, skin_weights[:, eligible].sum(axis=1), .75)
        displacement = np.zeros_like(vertices)
        weights_delta = np.zeros_like(fit_weights)
        before = []
        after = []
        for i in wrist_nodes:
            finger = int(digit_membership[i].argmax())
            on_digit = digit_membership[i, finger] > .48
            faces, tree = targets[finger] if on_digit else palm_target
            hit, normal, face_index, distance = tree.find_nearest(Vector(vertices[i]))
            if hit is None or distance > .03:
                continue
            alpha = (.64 if on_digit else .77) * gate[i]
            offset = np.array(hit)-vertices[i]
            displacement[i] = alpha * offset * min(1., .016/max(distance, 1e-7))
            tri = faces[face_index]
            p0,p1,p2 = skin_points[tri]
            bary = np.linalg.lstsq(np.column_stack((p1-p0,p2-p0)), np.array(hit)-p0, rcond=None)[0]
            coeff = np.clip([1-bary.sum(), *bary], 0., 1.)
            sample = (coeff @ skin_weights[tri]) / coeff.sum()
            allowed = combined[finger] + groups(names, side, ("Hand",)) if on_digit else eligible
            exported = np.zeros_like(sample)
            exported[allowed] = sample[allowed]
            if exported.sum() > .35:
                weights_delta[i] = .48*alpha*(exported/exported.sum() - fit_weights[i])
            before.append(float(distance))
            after.append((i, tree))
        # Smooth the displacement through wrist rings, without averaging the
        # actual shape of adjacent fingers or sinking into the palm.
        wrist_zone = gate*(1-smoothstep(lng, .012, .060))
        hand_zone = np.maximum(wrist_zone, .64*gate)[:, None]
        for _ in range(6):
            displacement += .50*hand_zone*(neighbors @ displacement-displacement)
            weights_delta += .48*hand_zone*(neighbors @ weights_delta-weights_delta)
        vertices += displacement
        fit_weights += weights_delta

        # A small thenar pad fills the thumb-to-wrist transition. Limit volume
        # on the palm side and taper it before the first thumb joint.
        lateral = (vertices-wrist) @ radial
        depth = (vertices-wrist) @ palmar
        pad = (smoothstep(lateral, .003, .018)*(1-smoothstep(lateral,.026,.042))
               *smoothstep(lng,.001,.029)*(1-smoothstep(lng,.040,.063))
               *smoothstep(depth,-.004,.009)*fit_weights[:, eligible].sum(axis=1))
        vertices += (.0023*pad)[:, None]*palmar
        final = [tree.find_nearest(Vector(vertices[i]))[3] for i, tree in after]
        result[side] = {
            "matched_vertices": len(before),
            "surface_gap_before_mm": (1000*np.quantile(before, [.5,.95])).tolist(),
            "surface_gap_after_mm": (1000*np.quantile(final, [.5,.95])).tolist(),
            "max_sculpt_mm": float(1000*np.linalg.norm(vertices[wrist_nodes]-starts[wrist_nodes],axis=1).max()),
        }
    fit_weights[fit_weights<1e-5] = 0
    fit_weights /= fit_weights.sum(axis=1, keepdims=True)
    return result
