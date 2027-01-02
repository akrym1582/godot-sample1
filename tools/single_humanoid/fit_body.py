"""Register the hidden fitting shell to the approved 91-bone bind and save a copy."""
import argparse
import hashlib
import json
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.sparse import csr_matrix
from scipy.spatial import cKDTree

RIG = "Traveler • Game Rig 91"
SOURCE = "00 | Fit form • technical only"
BODY = "Traveler • Fitting body 91"
COLLECTION = "07 | Registered fitting body (authoring only)"
SMOOTH = "Fitting • bend support"


def points(obj):
    xyz = np.empty(len(obj.data.vertices) * 3, dtype=np.float32)
    obj.data.vertices.foreach_get("co", xyz)
    return xyz.reshape((-1, 3)).astype(float)


def weights(obj, names):
    ids = {name: index for index, name in enumerate(names)}
    names_by_group = [group.name for group in obj.vertex_groups]
    result = np.zeros((len(obj.data.vertices), len(names)))
    for vertex in obj.data.vertices:
        for assignment in vertex.groups:
            name = names_by_group[assignment.group]
            if name in ids:
                result[vertex.index, ids[name]] = assignment.weight
    return result


def blend(value, start, end):
    x = np.clip((value - start) / (end - start), 0, 1)
    return x * x * (3 - 2 * x)


def legacy_anchors(path, mapping):
    with bpy.data.libraries.load(str(path), link=False) as (library, loaded):
        # The source armature is read only. No legacy object enters the scene.
        loaded.armatures = [name for name in library.armatures if "Rig" in name]
        if not loaded.armatures and len(library.armatures) == 1:
            loaded.armatures = library.armatures[:]
    if len(loaded.armatures) != 1:
        raise ValueError("Expected a single Traveler source armature")
    armature, = loaded.armatures
    result = {key: np.array(armature.bones[name].head_local) for key, name in mapping.items()}
    toes = {side: np.array(armature.bones[mapping[side + "Foot"]].tail_local)
            for side in ["Left", "Right"]}
    bpy.data.armatures.remove(armature)
    return result, toes


def register(xyz, weight, names, anchors, toe_targets, rig, mesh):
    indices = {name: i for i, name in enumerate(names)}
    game = {name: np.array(rig.bones[name].head_local) for name in names}
    difference = np.zeros((len(names), 3))
    for name, anchor in anchors.items():
        difference[indices[name]] = game[name] - anchor
    # Carry the original closed surface into the matching body stance. Local
    # translations keep the source hand and torso cross sections free of an
    # arbitrary bone-roll rotation.
    fitted = xyz + weight @ difference
    for side in ["Left", "Right"]:
        def palm_frame(joints):
            wrist = joints[side + "Hand"]
            length = joints[side + "MiddleProximal"] - wrist
            length /= np.linalg.norm(length)
            radial = joints[side + "IndexProximal"] - joints[side + "LittleProximal"]
            radial -= length*np.dot(radial, length)
            radial /= np.linalg.norm(radial)
            return wrist, np.column_stack((length, radial, np.cross(length, radial)))

        origin, old_frame = palm_frame(anchors)
        destination, new_frame = palm_frame(game)
        local = (xyz-origin) @ old_frame
        palm = destination + local @ new_frame.T
        parts = ("Hand", "Index", "Middle", "Ring", "Little", "Thumb")
        hand_groups = [i for i, name in enumerate(names)
                       if name.startswith(side) and name.removeprefix(side).startswith(parts)]
        hand_region = weight[:, hand_groups].sum(axis=1)*blend(local[:, 0], -.048, .020)
        fitted += hand_region[:, None]*(palm-fitted)

    def move(source, target, amount):
        src, dst = indices[source], indices[target]
        delta = weight[:, src] * np.clip(amount, 0, 1)
        weight[:, src] -= delta
        weight[:, dst] += delta

    for side, sign in [("Left", 1), ("Right", -1)]:
        foot, toe = side + "Foot", side + "Toes"
        lower, upper = side + "LowerLeg", side + "UpperLeg"
        z = xyz[:, 2]
        leg_side = blend(sign * xyz[:, 0], .014, .050) * (1 - blend(abs(xyz[:, 0]), .16, .21))
        area = leg_side * (1 - blend(z, .84, .992))
        axis = toe_targets[side] - anchors[foot]
        travel = (xyz - anchors[foot]) @ (axis / (axis @ axis))
        fit_joints = [foot, lower, upper]
        heights = [anchors[name][2] for name in fit_joints]
        offsets = [difference[indices[name]] for name in fit_joints]
        offset = PchipInterpolator(heights, offsets, axis=0)(np.clip(z, *heights[::2]))
        fitted = fitted*(1-area[:, None]) + (xyz+offset)*area[:, None]

        # Preserve heel, forefoot and ankle lengths independently. The instep
        # slopes into a lower toe box and stops inside the established boot.
        foot_zone = (1-blend(z, .073, .145))*area
        shape = (game[toe]-game[foot]) - axis
        fitted += (np.clip(travel, 0, 1.18)*foot_zone)[:, None]*shape
        fitted[:, 0] -= .10*foot_zone*(fitted[:, 0] - (game[foot][0]+shape[0]*np.clip(travel, 0, 1)))
        dorsal = blend(travel, .28, .89) * blend(z, .043, .091) * (1-blend(z, .093, .133))
        fitted[:, 2] -= area*dorsal*.018
        toe_transition = blend(travel, .40, 1.08)*(1-blend(z, .065, .125))

        # A smooth ankle-to-calf transition avoids carrying the previous
        # narrow leg stance into the ankle or transferring from the other leg.
        foot_share = (1-blend(z, .083, .176))*area
        knee_share = (1-blend(z, .474, .644))*(area-foot_share)
        weight *= (1-area[:, None])
        weight[:, indices[foot]] += foot_share*(1-toe_transition)
        weight[:, indices[toe]] += foot_share*toe_transition
        weight[:, indices[lower]] += knee_share
        weight[:, indices[upper]] += area-foot_share-knee_share
        thumb = anchors[side + "ThumbMetacarpal"]
        near_thumb = np.linalg.norm(xyz - thumb, axis=1)
        move(side + "Hand", side + "ThumbMetacarpal", 1 - blend(near_thumb, .012, .032))

    # Distribute the original rigid chest and base-of-neck ownership across
    # actual game joints. Preserve garment-side shoulder width and head shape.
    z = fitted[:, 2]
    move("Spine", "Chest", blend(z, 1.235, 1.372))
    move("Chest", "UpperChest", blend(z, 1.327, 1.425))
    neck_radius = np.linalg.norm(fitted[:, :2] - game["Neck"][:2], axis=1)
    neck_gate = 1 - blend(neck_radius, .050, .080)
    move("UpperChest", "Neck", neck_gate * blend(z, 1.445, 1.500))
    move("Head", "Neck", neck_gate * (1 - blend(z, 1.482, 1.551)))
    for side, sign in [("Left", 1), ("Right", -1)]:
        near_shoulder = blend(sign * fitted[:, 0], .071, .132)
        vertical = blend(z, 1.313, 1.400) * (1 - blend(z, 1.446, 1.500))
        move("UpperChest", side + "Shoulder", near_shoulder * vertical)
        move(side + "UpperArm", side + "Shoulder", .32 * near_shoulder * vertical)

    # The old waist cutout had a skirt-like lip below the pelvis. Fit its
    # front/back depth through the hip-to-thigh transition on the mannequin.
    # Leave the outside arm/hand surfaces and the committed garment alone.
    waist_band = blend(z, .902, .954)*(1-blend(z, 1.010, 1.115))
    waist_band *= 1-blend(abs(fitted[:, 0]), .159, .193)
    depth_center = .008
    depth = fitted[:, 1]-depth_center
    target_depth = .085+.013*blend(z, .948, 1.022)
    fitted[:, 1] -= .93*waist_band*np.sign(depth)*np.maximum(0,abs(depth)-target_depth)
    side = fitted[:, 0]-game["Hips"][0]
    rim = blend(abs(side), .129, .161)*(1-blend(z, .974, 1.026))
    fitted[:, 0] -= .007*waist_band*rim*np.sign(side)

    # The forefoot should stay below the existing boot vamp. Soften the
    # dorsal curve while preserving the heel and the pad at the ground.
    for side in ["Left", "Right"]:
        foot, toe = game[side+"Foot"], game[side+"Toes"]
        direction = toe-foot
        advance = ((fitted-foot) @ direction)/(direction @ direction)
        side_mask = fitted[:, 0]*foot[0]>0
        vamp = blend(advance, .22, .70)*blend(z, .037, .068)*(1-blend(z, .105, .157))
        fitted[:, 2] -= .006*side_mask*vamp

    # Relax voxel transitions locally along mesh edges. Smooth skin ownership
    # across the armpit and hip crease without weakening distant hand weights.
    ends = np.array([e.vertices[:] for e in mesh.edges])
    a, b = np.concatenate((ends, ends[:, ::-1])).T
    adjacent = csr_matrix((1/np.bincount(a)[a], (a,b)), shape=(len(fitted),len(fitted)))
    shoulder = blend(z, 1.260, 1.347)*(1-blend(z, 1.441, 1.502))
    hip = blend(z, .827, .919)*(1-blend(z, 1.036, 1.134))
    hip *= 1-blend(abs(fitted[:, 0]-game["Hips"][0]), .173, .216)
    mix = (.6*np.maximum(shoulder,hip))[:, None]
    for _ in range(16):
        weight += mix*(adjacent@weight-weight)

    # Relax the source shell where voxel unions formed a sharp waist rim or
    # instep seam. Preserve overall form using a two-sided smoothing pass.
    leg = 1-blend(z, .173, .274)
    shape_mix = (.8*np.maximum.reduce((leg,hip,shoulder)))[:, None]
    for _ in range(7):
        fitted += .42*shape_mix*(adjacent@fitted-fitted)
        fitted -= .45*shape_mix*(adjacent@fitted-fitted)
    for _ in range(11):
        fitted += .42*hip[:, None]*(adjacent@fitted-fitted)

    # Use a physical-radius pass along the outside hip. The old voxel rim
    # has much higher vertex density than the adjacent thigh, so graph-only
    # smoothing leaves an artificial edge just below the belt.
    outer_hip = hip*np.maximum(blend(abs(fitted[:, 0]), .088, .134),
                               blend(abs(fitted[:, 1]), .060, .088))
    pick = np.where(outer_hip>.035)[0]
    for _ in range(2):
        neighbor_tree = cKDTree(fitted)
        relaxed = fitted.copy()
        for index, neighbors in zip(pick, neighbor_tree.query_ball_point(fitted[pick], .035)):
            distance = np.linalg.norm(fitted[neighbors]-fitted[index], axis=1)
            cosine = (1-(distance/.035)**2)**2
            mean = np.average(fitted[neighbors], weights=cosine, axis=0)
            relaxed[index] += .78*outer_hip[index]*(mean-fitted[index])
        fitted=relaxed

    weight[weight < 1e-4] = 0
    sum_weight = weight.sum(axis=1)
    if not np.isfinite(fitted).all() or sum_weight.min() < .999:
        raise ValueError("Unweighted or invalid fitting surface")
    return fitted, weight / sum_weight[:, None]


def topology(mesh):
    graph = bmesh.new()
    graph.from_mesh(mesh)
    remaining = set(graph.verts)
    components = 0
    while remaining:
        components += 1
        pending = [remaining.pop()]
        while pending:
            vertex = pending.pop()
            for edge in vertex.link_edges:
                other = edge.other_vert(vertex)
                if other in remaining:
                    pending.append(other)
                    remaining.remove(other)
    result = {
        "vertices": len(graph.verts), "faces": len(graph.faces),
        "components": components,
        "non_manifold_edges": sum(not edge.is_manifold for edge in graph.edges),
        "euler": len(graph.verts) - len(graph.edges) + len(graph.faces),
        "volume_l": 1000 * abs(graph.calc_volume(signed=True)),
    }
    graph.free()
    if (result["components"], result["non_manifold_edges"], result["euler"]) != (1, 0, 2):
        raise ValueError(f"Fitting mesh is not a single closed surface: {result}")
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("legacy", type=Path, help="original Traveler.blend, for bind anchors")
    parser.add_argument("output", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    master = Path(bpy.data.filepath)
    if master.resolve() == args.output.resolve() or args.output.exists():
        raise ValueError("Use a new output path for the fitting master")
    rig = bpy.data.objects[RIG]
    source = bpy.data.objects[SOURCE]
    if len(rig.data.bones) != 91:
        raise ValueError("Expected the approved 91-bone rig")
    mapping_path = Path(__file__).resolve().parents[1] / "motion/profiles/traveler.json"
    mapping = json.loads(mapping_path.read_text())["bones"]
    anchors, toes = legacy_anchors(args.legacy, mapping)
    names = [bone.name for bone in rig.data.bones]
    xyz = points(source)
    fitted, weight = register(xyz, weights(source, names), names, anchors, toes, rig.data, source.data)
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from fit_anatomy import refine_hands, sculpt_torso, soften_feet
    joints = {bone.name: np.array(bone.head_local) for bone in rig.data.bones}
    sculpt_torso(fitted, weight, names, joints)
    soften_feet(fitted, weight, names, joints)
    skin = bpy.data.objects["02 | Near game surfaces • Skin"]
    hand_review = refine_hands(fitted, weight, names, joints, source.data,
                               skin.data, points(skin), weights(skin, names))
    collection = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(collection)
    obj = source.copy()
    obj.name = BODY
    obj.data = source.data.copy()
    obj.data.name = "Fitting suit • closed registered surface"
    obj.data.vertices.foreach_set("co", fitted.astype(np.float32).ravel())
    obj.data.polygons.foreach_set("use_smooth", np.ones(len(obj.data.polygons), dtype=bool))
    obj.data.update()
    collection.objects.link(obj)
    obj.vertex_groups.clear()
    for column, name in enumerate(names):
        indices = np.flatnonzero(weight[:, column])
        if not len(indices):
            continue
        group = obj.vertex_groups.new(name=name)
        for index in indices:
            group.add([int(index)], float(weight[index, column]), "REPLACE")
    z = fitted[:, 2]
    quality = blend(z, 1.252, 1.351)*(1-blend(z, 1.439, 1.505))
    group = obj.vertex_groups.new(name=SMOOTH)
    for index in np.flatnonzero(quality > .02):
        group.add([int(index)], float(quality[index]), "REPLACE")
    correction = obj.modifiers.new("Bend smoothing • fitting preview", "CORRECTIVE_SMOOTH")
    correction.vertex_group = group.name
    correction.smooth_type = "LENGTH_WEIGHTED"
    correction.factor = .62
    correction.iterations = 10
    correction.rest_source = "ORCO"
    obj["role"] = "Non-rendered fitting and collision study. Canonical 91-bone bind."
    obj.display_type = "SOLID"
    obj.color = (.11, .27, .34, 1)
    obj.hide_render = True
    collection.hide_render = True
    collection.hide_viewport = True
    material = bpy.data.materials.new("Fitting suit • matte blue")
    material.diffuse_color = (.11, .27, .34, 1)
    obj.data.materials.clear()
    obj.data.materials.append(material)
    metrics = topology(obj.data)
    metrics["source_sha256"] = hashlib.sha256(master.read_bytes()).hexdigest()
    metrics["legacy_sha256"] = hashlib.sha256(args.legacy.read_bytes()).hexdigest()
    metrics["deforming_groups"] = len(obj.vertex_groups)-1
    metrics["hand_surface"] = hand_review
    metrics["height_m"] = float(np.ptp(fitted[:, 2]))
    metrics["unweighted"] = int(sum(not v.groups for v in obj.data.vertices))
    text = bpy.data.texts.new("Traveler • Fit body build")
    text.write(json.dumps(metrics, indent=2))
    print("FIT_BODY",json.dumps(metrics),flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output), compress=True)


if __name__ == "__main__":
    main()
