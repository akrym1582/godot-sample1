"""Make an editor-only Traveler fitting mesh from the CC0 MPFB adult body."""
import argparse
import hashlib
import json
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector
import numpy as np
from scipy.interpolate import RBFInterpolator
from scipy.spatial import cKDTree
from scipy.sparse import csr_matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit_body import BODY, COLLECTION, RIG, points, topology, weights
from fit_anatomy import smoothstep
from graft_fit_hands import align_cycle, best_seam_phase, boundary_cycle, bridge, fractions
from graft_fit_hands import lerp_weights, reset_weights, sample
from refit_adult_body import load_reference


def register(xyz, landmarks, joints):
    source, target = [], []

    def mark(raw, final):
        source.append(raw)
        target.append(final)

    def anchor(name, final):
        mark(landmarks[name], final)

    def radial_station(a, b, c, d, fraction, radius, use_up=False):
        old = a + fraction * (b - a)
        new = c + fraction * (d - c)
        axis = Vector(b - a).normalized()
        rotate = axis.rotation_difference(Vector(d - c).normalized())
        first = axis.cross(Vector((0, 0, 1) if use_up else (0, -1, 0))).normalized()
        second = axis.cross(first)
        mark(old, new)
        for direction in (first, -first, second, -second):
            offset = radius * direction
            mark(old + np.array(offset), new + np.array(rotate @ offset))

    # Across the trunk, retain the donor's transverse and front/back span.
    for key, height, radius in (("pelvis", .988, .117), ("spine-4", 1.052, .105),
                                ("spine-3", 1.105, .093), ("spine-2", 1.187, .101),
                                ("spine-1", 1.323, .106), ("neck", 1.471, .049),
                                ("head", 1.557, .060)):
        a = landmarks[key]
        b = np.array([-.009, a[1] + .006, height])
        mark(a, b)
        for dx, dy in ((radius, 0), (-radius, 0), (0, radius), (0, -radius)):
            offset = np.array([dx, dy, 0.])
            mark(a + offset, b + offset)

    for tag, side in (("l-", "Left"), ("r-", "Right")):
        def joint(name):
            return joints[side + name]

        hip = joint("UpperLeg") - np.array([0, 0, .030])
        arm = (joint("UpperArm"), joint("LowerArm"), joint("Hand"))
        leg = (hip, joint("LowerLeg"), joint("Foot"))
        for names, centers, radii in (
            (("shoulder", "elbow", "hand"), arm, (.037, .024)),
            (("upper-leg", "knee", "ankle"), leg, (.055, .035)),
        ):
            for i, radius in enumerate(radii):
                a, b = [landmarks[tag + name] for name in names[i:i + 2]]
                c, d = centers[i:i + 2]
                for fraction in (.1, .5, .88):
                    radial_station(a, b, c, d, fraction, radius)
                anchor(tag + names[i], c)
            anchor(tag + names[-1], centers[-1])

        anchor(tag + "clavicle", joint("Shoulder"))
        ankle, ball = landmarks[tag + "ankle"], landmarks[tag + "foot-1"]
        toe = joint("Toes")
        radial_station(ankle, ball, joint("Foot"), toe, .7, .027, use_up=True)
        anchor(tag + "foot-1", toe)
        tip = landmarks[tag + "foot-2"]
        mark(tip, toe + np.array([0, -.050, -.021]))
        for dx, dy in ((0, .02), (-.027, -.15), (.032, -.15)):
            mark([ankle[0] + dx, ankle[1] + dy, 0.004],
                 [joint("Foot")[0] + dx, joint("Foot")[1] + dy, .004])

    source, target = np.array(source), np.array(target)
    warp = RBFInterpolator(source, target - source, kernel="thin_plate_spline", smoothing=.0007)
    return xyz + warp(xyz), float(np.max(np.linalg.norm(source + warp(source) - target, axis=1)))


def transfer(source, names, mesh):
    coordinates = points(mesh)
    source_points = points(source)
    original = weights(source, names)
    distances, nearest = cKDTree(source_points).query(coordinates, k=8)
    blend = 1. / (.004 ** 2 + distances ** 2)
    blend /= blend.sum(axis=1, keepdims=True)
    values = (original[nearest] * blend[:, :, None]).sum(axis=1)
    edges = np.array([e.vertices[:] for e in mesh.data.edges])
    rows, columns = np.concatenate((edges, edges[:, ::-1])).T
    averages = csr_matrix((1 / np.bincount(rows)[rows], (rows, columns)),
                          shape=(len(coordinates), len(coordinates)))
    for _ in range(4):
        values = .69 * values + .31 * (averages @ values)
    values[values < .001] = 0.
    values /= values.sum(axis=1, keepdims=True)
    return values


def divide(graph, center, axis, radius=None):
    def crosses(face):
        distances = [(v.co - center).dot(axis) for v in face.verts]
        if min(distances) > 0 or max(distances) < 0:
            return False
        return radius is None or (face.calc_center_median() - center).length < radius

    crossing = [face for face in graph.faces if crosses(face)]
    elements = {item for face in crossing for item in (*face.edges, *face.verts)}
    cut = bmesh.ops.bisect_plane(graph, geom=[*elements, *crossing], dist=1e-7,
                                plane_co=center, plane_no=axis)["geom_cut"]
    rim = {e for e in cut if isinstance(e, bmesh.types.BMEdge)}
    ring = boundary_cycle(rim)
    first = max((f for e in rim for f in e.link_faces),
                key=lambda f: (f.calc_center_median() - center).dot(axis))
    distal, queue = {first}, [first]
    while queue:
        for edge in queue.pop().edges:
            if edge in rim:
                continue
            for face in edge.link_faces:
                if face not in distal:
                    distal.add(face)
                    queue.append(face)
    if len(distal) < 30 or len(distal) > .36 * len(graph.faces):
        raise ValueError(f"Unexpected patch size at {center[:]}: {len(distal)}")
    return ring, distal


def sew(graph, donor, center, attach, axis, radius):
    inside, removed = divide(graph, center, axis, radius)
    outside, part = divide(donor, attach, axis, radius)
    layer = graph.verts.layers.deform.verify()
    old_weight = donor.verts.layers.deform.verify()
    ids = graph.verts.layers.int["Approved source vertex"]
    old_ids = donor.verts.layers.int["Approved source vertex"]
    bmesh.ops.delete(graph, geom=list(removed), context="FACES")

    vertices = {v for f in part for v in f.verts}
    mapping = {}
    for vertex in sorted(vertices, key=lambda item: item.index):
        new = graph.verts.new(vertex.co)
        reset_weights(new, layer, dict(vertex[old_weight].items()))
        if abs((vertex.co - attach).dot(axis)) > 2e-6:
            new[ids] = vertex[old_ids]
        mapping[vertex] = new
    for face in part:
        graph.faces.new([mapping[v] for v in face.verts])

    x = axis.cross(Vector((0, 1, 0))).normalized()
    y = axis.cross(x)
    inside = align_cycle(inside, center, x, y, 0.)
    outside = align_cycle([mapping[v] for v in outside], attach, x, y, 0.)
    outside = best_seam_phase(inside, outside, layer)
    in_arc, out_arc = fractions(inside), fractions(outside)
    middle = []
    for i in range(max(len(inside), len(outside))):
        phase = i / max(len(inside), len(outside))
        a, wa = sample(inside, in_arc, layer, phase)
        b, wb = sample(outside, out_arc, layer, phase)
        vertex = graph.verts.new(a.lerp(b, .5))
        reset_weights(vertex, layer, lerp_weights(wa, wb, .5))
        middle.append(vertex)
    bridge(graph, inside, middle)
    bridge(graph, middle, outside)
    return len(vertices), len(inside), len(outside)


def open_fitting_view(obj, previous, rig):
    scene = bpy.context.scene
    form = bpy.data.collections[COLLECTION]
    for layer in scene.view_layers:
        layer.layer_collection.children[form.name].exclude = True
    review = scene.view_layers.new("Fitting review")
    for child in review.layer_collection.children:
        child.exclude = child.name not in {form.name, rig.users_collection[0].name}
    form.hide_viewport = False
    previous.hide_viewport = True
    rig.hide_set(True, view_layer=review)
    if bpy.context.window:
        bpy.context.window.view_layer = review
        review.objects.active = obj
        obj.select_set(True)
        for area in bpy.context.screen.areas:
            if area.type == "VIEW_3D":
                view = area.spaces.active.region_3d
                view.view_location = (0., 0., .87)
                view.view_distance = 3.2
                view.view_perspective = "ORTHO"
                view.view_rotation = Vector((1.4, -4., .28)).to_track_quat("Z", "Y")
                area.spaces.active.overlay.show_overlays = False


def create(obj_path, target):
    rig, original = bpy.data.objects[RIG], bpy.data.objects[BODY]
    names = list(rig.data.bones.keys())
    joints = {b.name: np.array(b.head_local) for b in rig.data.bones}
    xyz, faces, landmarks = load_reference(obj_path, target)
    raw, residual = register(xyz, landmarks, joints)
    used = np.unique(np.concatenate(faces))
    floor = raw[used, 2].min()
    game_floor = points(original)[:, 2].min()
    raw[:, 2] += (game_floor - floor) * (1 - smoothstep(raw[:, 2], floor, .095))
    remap = {old: new for new, old in enumerate(used)}
    mesh = bpy.data.meshes.new("MPFB adult tissue • opaque fitting surface")
    mesh.from_pydata(raw[used].tolist(), [], [[remap[i] for i in f] for f in faces])
    obj = bpy.data.objects.new("MPFB fitting candidate", mesh)
    bpy.data.collections[COLLECTION].objects.link(obj)
    for group in original.vertex_groups:
        obj.vertex_groups.new(name=group.name)

    values = transfer(original, names, obj)
    graph = bmesh.new()
    graph.from_mesh(mesh)
    graph.verts.layers.int.new("Approved source vertex")
    layer = graph.verts.layers.deform.verify()
    graph.verts.ensure_lookup_table()
    group_ids = [obj.vertex_groups[name].index if name in obj.vertex_groups else -1 for name in names]
    for vertex, row in zip(graph.verts, values):
        reset_weights(vertex, layer, {group_ids[i]: float(row[i]) for i in np.flatnonzero(row)})

    patches = {}
    seams = [("Head", Vector((0, 0, 1)), Vector((0, 0, 1.484)), Vector((0, 0, 1.514)), None)]
    for side in ("Left", "Right"):
        hand = Vector(joints[side + "Hand"])
        axis = (hand - Vector(joints[side + "LowerArm"])).normalized()
        seams.append((side, axis, hand - .093 * axis, hand - .061 * axis, .080))

    for name, axis, center, attach, radius in seams:
        saved = bmesh.new()
        saved.from_mesh(original.data)
        saved.verts.index_update()
        old_ids = saved.verts.layers.int.new("Approved source vertex")
        for vertex in saved.verts:
            vertex[old_ids] = vertex.index + 1
        patches[name] = sew(graph, saved, center, attach, axis, radius)
        saved.free()

    bmesh.ops.recalc_face_normals(graph, faces=list(graph.faces))
    for face in graph.faces:
        face.smooth = True
    graph.to_mesh(mesh)
    graph.free()
    mesh.materials.append(original.data.materials[0])
    modifier = obj.modifiers.new("Traveler 91-bone rig", "ARMATURE")
    modifier.object = rig
    obj.hide_render = True
    obj["role"] = "CC0 MPFB-based editor fitting form; excluded from game export"

    ids = np.array([v.value for v in mesh.attributes["Approved source vertex"].data])
    selected = ids > 0
    original_points = points(original)
    assert selected.sum() >= 2000
    assert np.array_equal(points(obj)[selected], original_points[ids[selected] - 1])
    assert np.allclose(weights(obj, names)[selected], weights(original, names)[ids[selected] - 1], atol=1e-6)
    # The underarm folds at raised poses. Limit correction to the donor
    # shoulder transition, away from the retained head and hands.
    x, _, z = points(obj).T
    influence = (smoothstep(abs(x + .01), .090, .133)
                 * (1 - smoothstep(abs(x + .01), .166, .215))
                 * smoothstep(z, 1.283, 1.323)
                 * (1 - smoothstep(z, 1.388, 1.449)))
    group = obj.vertex_groups.new(name="Underarm • fitting pose smoothing")
    for index in np.flatnonzero((influence > .01) & ~selected):
        group.add([int(index)], float(influence[index]), "REPLACE")
    correction = obj.modifiers.new("Underarm • fitting pose smoothing", "CORRECTIVE_SMOOTH")
    correction.vertex_group = group.name
    correction.smooth_type = "LENGTH_WEIGHTED"
    correction.factor = .65
    correction.iterations = 7
    metrics = topology(mesh)
    metrics.update(landmark_max_residual_mm=1000 * residual, seams=patches,
                   preserved_source_vertices=int(selected.sum()), donor_face_count=len(faces),
                   donor_project="MakeHuman Community MPFB v2.0.18",
                   donor_revision="d0a32e57a7f915cb2f2b95410e2117648c7bbb7e",
                   donor_asset_license="CC0 1.0",
                   source_sha256=hashlib.sha256(obj_path.read_bytes()).hexdigest(),
                   adult_target_sha256=hashlib.sha256(target.read_bytes()).hexdigest())
    original.name = "Traveler • Previous fitting body"
    obj.name = BODY
    bpy.data.texts.new("MPFB fitting provenance").write(json.dumps(metrics, indent=2))
    open_fitting_view(obj, original, rig)
    return metrics


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("obj", type=Path)
    parser.add_argument("target", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if args.output.exists():
        raise FileExistsError(args.output)
    print("MPFB_FITTING", json.dumps(create(args.obj, args.target)), flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output), compress=True)


if __name__ == "__main__":
    main()
