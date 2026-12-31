"""Cut the original smile along its crease and sculpt a recessed oral cavity."""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

# From scripts/traveler_glb.py --contact-map for the SHA-pinned originals.
# Each range lies in Skin. Teeth, tongue and palate replace the flat inserts.
PARTS = {
    "Traveler.glb": (15454, 16538, 19700, 20025, 20145, 21249, 21867),
    "TravelFar.glb": (1856, 1989, 2421, 2477, 2477, 2696, 2808),
}
# Millimetres in the neutral portrait, with +Z toward the viewer. The mouth
# line is slightly oblique to the model axes. Both LODs share one hinge.
CENTER = np.array([10.89685, 1550.32426, 90.90866])
FRAME = np.array([[.99044073, .01012887, .13756658],
                  [-.01003256, .99994870, -.00139346],
                  [-.13757364, 0., .99049154]])
HINGE = (CENTER + FRAME @ [0., 38., -88.]) / 1000.


def smooth(lo, hi, value):
    t = np.clip((value-lo)/(hi-lo), 0, 1)
    return t*t*(3-2*t)


def opening(x):
    return .86*np.clip(1.-(x/16.8)**2, 0., 1.)**.92


def sculpt(name, arrays, triangles, head, jaw):
    face_end, rouge, smile, dew, dew_end, inside, end = PARTS[name]
    local = (arrays["POSITION"]*1000.-CENTER) @ FRAME
    x, y, z = local.T
    original = len(x)
    # An upper and lower lip are already separate connected islands. The
    # lower vermilion follows the mandible, with soft tissue at the corners.
    lip_faces = triangles[(triangles[:, 0]>=rouge) & (triangles[:, 0]<smile)] - rouge
    edges = np.vstack([lip_faces[:, [0, 1]], lip_faces[:, [1, 2]]])
    n = smile-rouge
    count, labels = connected_components(coo_matrix((np.ones(len(edges)), edges.T),
                                                   shape=(n, n)), directed=False)
    if count != 2:
        raise ValueError("Expected separate upper and lower lip islands")
    lower = labels == labels[np.argmin(y[rouge:smile])]
    corner = opening(x)
    fraction = np.zeros(original)
    fraction[rouge:smile] = corner[rouge:smile]*lower
    fraction[smile:dew] = corner[smile:dew]*(y[smile:dew]<0)
    fraction[dew:dew_end] = corner[dew:dew_end]
    # Broaden the motion across the chin and feather into the cheeks and
    # underside of the jaw, leaving the upper face and neck undisturbed.
    chin = smooth(-67., -36., y)*smooth(-42., -12., z)*(1.-smooth(28., 69., abs(x)))
    blend = smooth(0., 24., -y)
    # Keep the underlying skin just inside the lip margin. The coarse LOD
    # interpolates across much longer edges underneath the vermilion.
    cushion = .10 if name=="TravelFar.glb" else .055
    skin_opening = corner + cushion*smooth(0., .22, corner)
    fraction[:face_end] = ((y<0)*((1.-blend)*skin_opening+blend*.88)*chin)[:face_end]
    j = arrays["JOINTS_0"]
    w = arrays["WEIGHTS_0"]
    active = fraction > .00001
    if not np.all((j[active, 0] == head) & (w[active, 0] > .99999)):
        raise ValueError("Jaw mask extends outside rigid head weights")
    j[active, 1] = jaw
    w[active, 1] = fraction[active]
    w[active, 0] = 1.-fraction[active]

    extra = {key: [] for key in arrays}
    def vertex(point, normal, color, weight):
        index = original + len(extra["POSITION"])
        extra["POSITION"].append((CENTER + FRAME @ point)/1000.)
        extra["NORMAL"].append(normal/np.linalg.norm(normal))
        extra["COLOR_0"].append(np.rint(color))
        extra["JOINTS_0"].append([head, jaw, 0, 0])
        extra["WEIGHTS_0"].append([1.-weight, weight, 0., 0.])
        return index

    # Split intersected triangles exactly on their original edges. Coincident
    # lips share a neutral surface, but their different weights open a slit.
    seams = {}
    inner_rim = {}
    def crossing(a, b, bottom):
        a, b = sorted((int(a), int(b)))
        t = -y[a]/(y[b]-y[a])
        point = local[a]*(1.-t) + local[b]*t
        influence = opening(point[0]) if bottom else 0.
        if a < face_end and bottom:
            influence += cushion*smooth(0., .22, influence)
        key = a, b, bool(influence)
        if key not in seams:
            normal = arrays["NORMAL"][[a, b]]
            color = arrays["COLOR_0"][[a, b]]
            seams[key] = vertex(point, normal[0]*(1.-t)+normal[1]*t,
                                color[0]*(1.-t)+color[1]*t, influence)
        return seams[key]

    first = triangles[:, 0]
    cut = ((first<face_end) | ((first>=smile) & (first<dew)))
    cut &= (y[triangles].min(1)<0) & (y[triangles].max(1)>=0)
    cut &= (abs(x[triangles]).min(1)<19.) & (z[triangles].min(1)>-12.)
    retained = triangles[~cut & ((first<inside) | (first>=end))]
    added = []
    for tri in triangles[cut]:
        for bottom in (False, True):
            polygon = []
            rim = []
            for a, b in zip(tri, np.roll(tri, -1)):
                if (y[a]<0) == bottom:
                    polygon.append(a)
                if (y[a]<0) != (y[b]<0):
                    edge = crossing(a, b, bottom)
                    polygon.append(edge)
                    if bottom and smile <= tri[0] < dew:
                        rim.append(edge)
                        if edge not in inner_rim:
                            point = (extra["POSITION"][edge-original]*1000.-CENTER) @ FRAME
                            point[2] -= 5.
                            point[1] -= .9
                            weight = extra["WEIGHTS_0"][edge-original][1]
                            inner_rim[edge] = vertex(point, FRAME[:, 2],
                                                     np.array([.11, .014, .021, 1.])*65535, weight)
            if len(rim)==2:
                a, b = rim
                added.extend(([a, b, inner_rim[a]], [b, inner_rim[b], inner_rim[a]]))
            for k in range(2, len(polygon)):
                added.append([polygon[0], polygon[k-1], polygon[k]])

    # A curved lining recedes from the cut. Rounded enamel and the tongue
    # sit in front of it, behind the lip surface even when fully closed.
    def surface(columns, rows, half_width, shape):
        grid = []
        for t in np.linspace(0., 1., rows):
            row = []
            for u in np.linspace(-1., 1., columns):
                h, depth, weight, rgb = shape(u, t)
                row.append(vertex([half_width*u, h, depth], FRAME[:, 2],
                                  np.array([*rgb, 1.])*65535, weight))
            if grid:
                for k in range(columns-1):
                    a, b = grid[-1][k:k+2]
                    c, d = row[k:k+2]
                    added.extend(([a, b, c], [b, d, c]))
            grid.append(row)

    def lining(u, t):
        side = u*u
        rim = abs(2*t-1)
        depth = -12. + 5.*side + (10.8-7.*side)*rim**3
        tint = .108 + .048*rim**3 + .016*side
        return (t-.5)*3.6, depth, (1.-t)*opening(u*20.5), (tint,.007,.017)

    def enamel(u, t):
        height = 2.2*t - 1.85 + 1.3*u*u + .12*abs(np.sin(u*8.))
        light = (.78-.32*u*u)*(.9+.1*np.sin(t*np.pi))
        return height, -2.5-3.8*u*u+.32*np.sin(t*np.pi), 0., (light,light*.83,light*.70)

    def tongue(u, t):
        arch = (1.-u*u)
        return (-1.3 + 3.12*t*arch, -4.-3.*u*u-.7*t*t, .81,
                (.31+.14*t*arch, .046+.039*t*arch, .064+.038*t*arch))

    detail = 41 if name=="Traveler.glb" else 23
    surface(detail, 11, 20.5, lining)
    surface(detail, 4, 12.6, enamel)
    surface(detail, 6, 12.2, tongue)
    # Compact away only the deprecated flat inner strips. Outer vertex data
    # and interpolation stay in their original order.
    result = {}
    for key, source in arrays.items():
        result[key] = np.concatenate((source[:inside], source[end:], np.asarray(extra[key], source.dtype)))
    faces = np.vstack((retained, added)).astype(np.int64)
    faces[faces>=end] -= end-inside
    if faces.max() >= len(result["POSITION"]) or faces.min()<0:
        raise ValueError("Invalid mouth indices")
    print(name, "jaw mask", int(active.sum()), "cut", int(cut.sum()),
          "replaced inner vertices", end-inside, "new", len(extra["POSITION"]))
    return result, faces.astype(triangles.dtype), int(active.sum())
