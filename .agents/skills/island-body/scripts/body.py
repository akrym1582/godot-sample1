"""Editable T-pose volumes. Z up, facing -Y. Dimensions relative to stature."""
from math import cos, sin, tau
import bpy
import bmesh


def mesh(name, verts, faces, color, thickness=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    if data.validate():
        raise ValueError(name)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    mat = bpy.data.materials.get(color) or bpy.data.materials.new(color)
    mat.diffuse_color = (*[int(color[i:i+2], 16)/255 for i in (0, 2, 4)], 1)
    data.materials.append(mat)
    for poly in data.polygons:
        poly.use_smooth = True
    if thickness:
        mod = obj.modifiers.new("Cloth", 'SOLIDIFY')
        mod.thickness = thickness
        mod.offset = 0
    return obj


def grid(name, rows, color, wrap=False, caps=False, thickness=0):
    n = len(rows[0])
    faces = []
    for i in range(0, (len(rows)-1)*n, n):
        for j in range(n if wrap else n-1):
            k = (j+1) % n
            faces.append((i+j, i+k, i+n+k, i+n+j))
    if caps:
        faces.extend([tuple(reversed(range(n))), tuple(range(n*(len(rows)-1), n*len(rows)))])
    return mesh(name, [v for row in rows for v in row], faces, color, thickness)


SKIN = "db8861"
INK = "170e18"


def loft(name, sections, color=SKIN, axis=0, n=32):
    rows = []
    for z, x, y, a, b in sections:
        ring = [(x+a*cos(t*tau/n), y+b*sin(t*tau/n), z) for t in range(n)]
        rows.append([(axis*w, v, u) for u, v, w in ring] if axis else ring)
    return grid(name, rows, color, True, True)


def body(p):
    s = p.shoulder
    # height, lateral centre, depth centre, half-width, half-depth
    loft("Torso", [(z, 0, y, a, b) for z, y, a, b in [
        (.445, .009, .047, .040), (.484, .005, .093, .068),
        (.525, 0, .092, .064), (.585, 0, .073, .053),
        (.64, -.002, .084, .061), (.696, -.005, .098, .071),
        (.735, 0, s, .061), (.758, .004, s*.87, .048),
        (.777, .006, .052, .039), (.79, .006, .032, .032)]])
    loft("Neck", [(.759, 0, .008, .04, .039), (.805, 0, .007, .031, .035),
                  (.87, 0, .008, .036, .038)])
    for d, side in [(1, ".L"), (-1, ".R")]:
        loft("Leg"+side, [(z, d*x, y, a, b) for z,x,y,a,b in [
            (.03,.059,0,.019,.023), (.09,.058,0,.018,.021),
            (.17,.056,.009,.031,.036), (.21,.055,.004,.032,.033),
            (.26,.054,-.006,.029,.032), (.29,.054,-.004,.032,.035),
            (.38,.053,-.004,.043,.052), (.461,.049,.004,.047,.059),
            (.505,.047,.003,.042,.052)]], "252337")
        loft("Foot"+side, [(0,d*.059,-.04,.031,.077),(.02,d*.059,-.04,.032,.078),
                           (.039,d*.059,-.018,.026,.05),(.063,d*.059,0,.019,.024)], INK)
        loft("Arm"+side, [(x,z,0,a,b) for x,z,a,b in [
            (s*.69,.731,.028,.033), (s,.725,.039,.041),
            (s+.035,.723,.033,.034), (.208,.721,.026,.026),
            (.254,.72,.022,.023), (.288,.72,.026,.026),
            (.387,.72,.014,.017), (.412,.72,.012,.017)]], axis=d)
        loft("Palm"+side, [(.392,.72,0,.012,.016),(.427,.72,-.002,.014,.026),
                           (.449,.72,0,.011,.024)], axis=d)
        for i, length in enumerate([.042,.048,.044,.035]):
            y = (i-1.5)*.012
            loft("Digit%d%s" % (i, side), [(.444,.72,y,.009,.0059),
                 (.45+length*.55,.719,y,.007,.0055),(.45+length,.715,y,.004,.004)],axis=d,n=12)
        loft("Thumb"+side, [(.414,.717,-.017,.01,.01),(.434,.707,-.03,.009,.009),
                           (.453,.705,-.037,.006,.006)],axis=d,n=12)
    loft("BaseLayer", [(z,0,0,a,b) for z,a,b in [
        (.435,.104,.086),(.525,.098,.074),(.585,.081,.064),(.645,.093,.071),
        (.7,.105,.082),(.743,s+.002,.068),(.769,.085,.052),(.786,.039,.044)]], "274954")
