"""Create an editable, separately staged 91-bone Traveler master."""
import argparse
from collections import defaultdict
from pathlib import Path
import json
import sys

from mathutils import Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from master_io import (BLINK, BODY, CLOTH, CONTRACT, CONVERT, LODS, MOTION, MOTION_BIND, PARTS, RIG, ROOT,
                       accessor, bpy, contract, folder, np, parents_of, put_text, read,
                       rest_matrices, selector, transform_points)


def create_rig(data):
    armature = bpy.data.armatures.new(RIG)
    rig = bpy.data.objects.new(RIG, armature)
    folder("01 | Game skeleton").objects.link(rig)
    rig.show_in_front = True
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    rests = rest_matrices(data)
    parents = parents_of(data)
    for name, rest in zip(data["joints"], rests):
        bone = armature.edit_bones.new(name)
        bone.tail = Vector((0., .025, 0.))
        bone.matrix = CONVERT @ rest
    for child, parent in parents.items():
        armature.edit_bones[data["joints"][child]].parent = armature.edit_bones[data["joints"][parent]]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pose in rig.pose.bones:
        pose.rotation_mode = "QUATERNION"
    rig.animation_data_create()
    return rig


def bind(obj, rig):
    obj.parent = rig
    modifier = obj.modifiers.new("Game bone weights", "ARMATURE")
    modifier.object = rig


def create_body(collection, rig, doc, payload):
    for part in PARTS:
        node = next(node for node in doc["nodes"] if node["name"] == part)
        item = doc["meshes"][node["mesh"]]["primitives"][0]
        a = {key: accessor(doc, payload, index) for key, index in item["attributes"].items()}
        mesh = bpy.data.meshes.new(collection.name + " • " + part)
        xyz = transform_points(a["POSITION"], True)
        faces = accessor(doc, payload, item["indices"]).reshape(-1, 3)
        mesh.from_pydata(xyz.tolist(), [], faces.tolist())
        obj = bpy.data.objects.new(mesh.name, mesh)
        obj["game_part"] = part
        collection.objects.link(obj)
        bind(obj, rig)
        mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), dtype=bool))
        normals = transform_points(a["NORMAL"], True)
        mesh.normals_split_custom_set_from_vertices(normals.tolist())
        point_ids = mesh.attributes.new("SourceVertexId", "INT", "POINT")
        point_ids.data.foreach_set("value", np.arange(len(xyz), dtype=np.int32))
        normal = mesh.attributes.new("GameNormal", "FLOAT_VECTOR", "POINT")
        normal.data.foreach_set("vector", normals.ravel())
        color = mesh.color_attributes.new("Paint", "FLOAT_COLOR", "POINT")
        color.data.foreach_set("color", (a["COLOR_0"].astype(np.float32)/65535.).ravel())
        material = bpy.data.materials.new(mesh.name)
        material.use_nodes = True
        shader = material.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Roughness"].default_value = doc["materials"][item["material"]]["pbrMetallicRoughness"]["roughnessFactor"]
        paint = material.node_tree.nodes.new("ShaderNodeVertexColor")
        paint.layer_name = "Paint"
        material.node_tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])
        mesh.materials.append(material)

        joints = np.column_stack([values for key, values in a.items() if key.startswith("JOINTS")])
        weights = np.column_stack([values for key, values in a.items() if key.startswith("WEIGHTS")])
        names = [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
        groups = {name: obj.vertex_groups.new(name=name) for name in names}
        assignments = defaultdict(list)
        for slot in range(joints.shape[1]):
            layer = mesh.attributes.new(f"GameBindSlot{slot}", "INT", "POINT")
            layer.data.foreach_set("value", joints[:, slot].astype(np.int32))
            for vertex in np.flatnonzero(weights[:, slot] > 0.):
                assignments[int(joints[vertex, slot]), float(weights[vertex, slot])].append(int(vertex))
        for (joint, weight), vertices in assignments.items():
            groups[names[joint]].add(vertices, weight, "REPLACE")
        if part == BLINK:
            obj.shape_key_add(name="Basis")
            key = obj.shape_key_add(name=BLINK)
            delta = transform_points(accessor(doc, payload, item["targets"][0]["POSITION"]), True)
            key.data.foreach_set("co", (xyz+delta).ravel())
        print("EDITABLE", collection.name, part, len(xyz), flush=True)


def create_fit_form(path, rig):
    # Import just the closed shell. The legacy authoring armature and visible
    # render skin remain in their source file.
    with bpy.data.libraries.load(str(path), link=False) as (src, dst):
        name, = [name for name in src.objects if name.startswith("00 | Fit form")]
        dst.objects = [name]
    obj, = dst.objects
    all_groups = {legacy: canonical for canonical, legacy in BODY.items()}
    for group in obj.vertex_groups:
        group.name = all_groups.get(group.name, group.name)
    if any(group.name not in rig.data.bones for group in obj.vertex_groups):
        raise ValueError("Fit form uses an unmapped source joint.")
    obj.modifiers.clear()
    form = folder("04 | Closed fit form (measurement only)")
    form.objects.link(obj)
    bind(obj, rig)
    obj.hide_render = True
    form.hide_viewport = True
    obj.modifiers[-1].use_deform_preserve_volume = True


def create_cloth(source):
    meshes = folder("05 | Tailored D sleeve geometry (technical)")
    meshes.hide_render = True
    meshes.hide_viewport = True
    for side, panel in enumerate(source["panels"]):
        cage = bpy.data.meshes.new(f"Sleeve {side} • Simulation")
        rest = transform_points(np.asarray(panel["rest"]), True)
        triangles = np.asarray(panel["triangles"]).reshape(-1, 3)
        cage.from_pydata(rest.tolist(), [], triangles.tolist())
        obj = bpy.data.objects.new(cage.name, cage)
        meshes.objects.link(obj)
        obj["sleeve_side"] = side
        for label, values in (("PinSite", panel["pin_sites"]), ("Cuff", panel["cuff"]),
                              ("MaterialPointId", list(range(len(rest))))):
            attr = cage.attributes.new(label, "INT", "POINT")
            attr.data.foreach_set("value", np.asarray(values, dtype=np.int32))
        unfolded = cage.attributes.new("MaterialMetres", "FLOAT_VECTOR", "POINT")
        unfolded.data.foreach_set("vector", np.asarray(panel["cut"]["metric"]["material"], dtype=np.float32).ravel())
        obj["roles"] = json.dumps({"rings": panel["rings"], "render_transfer": "Tailored D contract"})


def create_pattern_reference(pattern):
    collection = folder("06 | Tanmono pattern comparison (not exported)")
    collection.hide_viewport = True
    collection.hide_render = True
    for part in sorted(set(pattern["names"])):
        nodes = [i for i, name in enumerate(pattern["names"]) if name == part]
        index = {node: i for i,node in enumerate(nodes)}
        x, y, _, _ = pattern["layout"][part]
        coords = [((pattern["mm"][i][0]+x)*.001,(pattern["mm"][i][1]+y)*.001,0.) for i in nodes]
        faces = [[index[v] for v in face] for face in pattern["faces"] if face[0] in index]
        mesh = bpy.data.meshes.new(part + " • Pattern")
        mesh.from_pydata(coords,[],faces)
        ids = mesh.attributes.new("PatternVertexId","INT","POINT")
        ids.data.foreach_set("value",np.asarray(nodes,dtype=np.int32))
        collection.objects.link(bpy.data.objects.new(mesh.name,mesh))


def create_actions(path, rig, data):
    doc, payload = read(path)
    put_text(MOTION_BIND, contract(doc, payload))
    parents = parents_of(data)
    rests = rest_matrices(data)
    catalog = {}
    for clip in doc["animations"]:
        action = bpy.data.actions.new(clip["name"])
        action.use_fake_user = True
        entries = []
        for track in clip["channels"]:
            target = track["target"]
            i = data["joints"].index(doc["nodes"][target["node"]]["name"])
            kind = target["path"]
            rest = rests[parents[i]].inverted() @ rests[i] if i in parents else rests[i]
            # Blender's root bone has a world Z-up rest. Its pose basis is
            # still multiplied relative to the exact glTF root transform.
            sample = clip["samplers"][track["sampler"]]
            times = accessor(doc, payload, sample["input"]).ravel()
            values = accessor(doc, payload, sample["output"])
            if kind == "rotation":
                q = rest.to_quaternion().inverted()
                curves = [q @ Quaternion((v[3], *v[:3])) for v in values]
                key = "rotation_quaternion"
            elif kind == "translation":
                q = rest.to_quaternion().inverted()
                curves = [q @ (Vector(v)-rest.translation) for v in values]
                key = "location"
            else:
                raise ValueError("Unsupported pose track: "+kind)
            bone = rig.pose.bones[data["joints"][i]]
            frames = 1. + times*30.
            for axis, col in enumerate(np.asarray(curves).T):
                fc = action.fcurves.new(bone.path_from_id(key), index=axis, action_group=bone.name)
                fc.keyframe_points.add(len(frames))
                fc.keyframe_points.foreach_set("co", np.column_stack((frames,col)).ravel())
                for point in fc.keyframe_points:
                    point.interpolation = "LINEAR"
            entries.append([i, kind, times.tolist()])
        catalog[action.name] = entries
    put_text(MOTION, catalog)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("seed", type=Path)
    parser.add_argument("fit_source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--pattern", type=Path, help="Optional comparison pattern JSON from the tanmono branch.")
    args = parser.parse_args(selector())
    if args.output.exists() or args.output.suffix != ".blend":
        raise ValueError("Use a new .blend path.")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    near, n_payload = read(args.seed / LODS["Near"])
    data = contract(near, n_payload)
    if len(data["nodes"]) != 91:
        raise ValueError("The master requires the game-standard bind contract.")
    put_text(CONTRACT, data)
    rig = create_rig(data)
    for index, (lod, filename) in enumerate(LODS.items(), 2):
        doc, payload = read(args.seed / filename)
        if contract(doc,payload) != data:
            raise ValueError("LOD binding contracts disagree.")
        collection = folder(f"0{index} | {lod} game surfaces")
        create_body(collection, rig, doc, payload)
        if lod == "Far":
            collection.hide_render = True
            collection.hide_viewport = True
    create_fit_form(args.fit_source, rig)
    source = json.loads((ROOT / "art/cloth/pocket-cuff-tailored.json").read_text())
    spread = json.loads((ROOT / "art/cloth/spread-cut.json").read_text())
    for lod in ("near", "far"):
        source["panels"][0]["cut"][lod] = spread[0][lod]
    source["far_rebind"] = json.loads((ROOT / "art/cloth/pocket-oriented.json").read_text())
    put_text(CLOTH, source)
    create_cloth(source)
    if args.pattern:
        # Retain the failed fitting reference independently of runtime cloth.
        pattern = json.loads(args.pattern.read_text())
        put_text("Tanmono • separate fitting comparison", pattern)
        create_pattern_reference(pattern)
    create_actions(args.seed / "Actions.glb", rig, data)
    bpy.context.scene.render.fps = 30
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.objects.active = rig
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()), compress=True)


if __name__ == "__main__":
    main()
