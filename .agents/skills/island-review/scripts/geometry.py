"""Measurements on evaluated geometry. No writes to the source mesh."""
import numpy as np
from mathutils import Vector


def indices(collection, key, width=1):
    values = np.empty(len(collection) * width, dtype=np.int32)
    collection.foreach_get(key, values)
    return values


def topology(data):
    # Evaluated meshes can have more vertices than their source shape keys.
    # Read incidence directly, without importing those layers into a BMesh.
    edges = indices(data.edges, "vertices", 2).reshape(-1, 2)
    edge_ids = indices(data.loops, "edge_index")
    starts = indices(data.loops, "vertex_index")
    faces = indices(data.polygons, "loop_total")
    uses = np.bincount(edge_ids, minlength=len(edges))
    # Both loops starting at the same end means two faces run the same way.
    forward = np.bincount(edge_ids[starts == edges[edge_ids, 0]], minlength=len(edges))
    degree = np.bincount(edges.ravel(), minlength=len(data.vertices))

    parent = list(range(len(data.vertices)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    islands = len(parent)
    for left, right in zip(edges[:, 0].tolist(), edges[:, 1].tolist()):
        a, b = root(left), root(right)
        if a != b:
            parent[b] = a
            islands -= 1
    return dict(islands=islands,
                open_edges=np.count_nonzero(uses == 1),
                wire_edges=np.count_nonzero(uses == 0),
                crowded_edges=np.count_nonzero(uses > 2),
                flipped_neighbors=np.count_nonzero((uses == 2) & (forward != 1)),
                high_valence=np.count_nonzero(degree >= 6),
                quads=np.count_nonzero(faces == 4),
                faces=len(faces))


def profile(tree, bounds):
    """Sample a centered head facing -Y from a plane in front of it."""
    low, high = bounds
    h = high.z-low.z
    result = {}
    for label, fraction in [('chin',.10), ('lip',.21), ('nose',.33),
                            ('bridge',.45), ('brow',.56), ('forehead',.70)]:
        start = Vector(((low.x+high.x)/2, low.y-h, low.z+h*fraction))
        hit = tree.ray_cast(start, Vector((0,1,0)))[0]
        result[label] = None if hit is None else round((high.y-hit.y)/h, 5)
    return result
