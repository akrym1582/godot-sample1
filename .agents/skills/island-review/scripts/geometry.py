"""Measurements on evaluated geometry. No writes to the source mesh."""
import bmesh
from mathutils import Vector


def topology(data):
    bm = bmesh.new()
    try:
        bm.from_mesh(data)
        # Separate intentional open seams from edges shared by 3+ faces.
        remaining = set(bm.verts)
        islands = 0
        while remaining:
            islands += 1
            stack = [remaining.pop()]
            while stack:
                vertex = stack.pop()
                for edge in vertex.link_edges:
                    other = edge.other_vert(vertex)
                    if other in remaining:
                        remaining.remove(other)
                        stack.append(other)
        return dict(islands=islands,
                    open_edges=sum(e.is_boundary for e in bm.edges),
                    wire_edges=sum(e.is_wire for e in bm.edges),
                    crowded_edges=sum(len(e.link_faces)>2 for e in bm.edges),
                    flipped_neighbors=sum(e.is_manifold and not e.is_contiguous for e in bm.edges),
                    high_valence=sum(len(v.link_edges)>=6 for v in bm.verts),
                    quads=sum(len(f.verts)==4 for f in bm.faces),
                    faces=len(bm.faces))
    finally:
        bm.free()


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
