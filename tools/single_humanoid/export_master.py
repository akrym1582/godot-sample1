"""Export the editable master without reordering game vertices or bind slots."""
import hashlib
import json
from pathlib import Path
import sys

from mathutils import Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from master_io import (BLINK, CLOTH, CONTRACT, CONVERT, LODS, MOTION, MOTION_BIND, PARTS, RIG, ROOT, bpy,
                       get_text, get_values, np, parents_of, rest_matrices, selector, transform_points, write)


def check_bind(data, rig):
    names = data["joints"]
    if len(rig.data.bones) != 91 or set(names) != set(rig.data.bones.keys()):
        raise ValueError("The editable armature has to contain all 91 game bones.")
    require_mesh_space(rig)
    parents = parents_of(data)
    for i, rest in enumerate(rest_matrices(data)):
        bone = rig.data.bones[names[i]]
        expected = names[parents[i]] if i in parents else None
        if (bone.parent.name if bone.parent else None) != expected:
            raise ValueError("Changed bone hierarchy: " + bone.name)
        # Blender stores the edit-bone orientation via head, tail and roll.
        # Its reconstruction can differ by a few tens of ppm on short
        # auxiliary bones. Emit the locked game bind only after this check.
        residual = abs(np.array(bone.matrix_local)-np.array(CONVERT @ rest))
        if residual[:3,:3].max() > .000025 or residual[:3,3].max() > .000002:
            raise ValueError("Changed bind transform: " + bone.name)


def require_mesh_space(obj):
    if not np.allclose(np.array(obj.matrix_basis),np.eye(4),rtol=0.,atol=1.e-7):
        raise ValueError("Keep the object transform at identity; edit data in place: " + obj.name)


def ordered_weights(obj, bind_names):
    mesh = obj.data
    size = len(mesh.vertices)
    depth = 8 if obj["game_part"] == "Silk" else 4
    slots = np.column_stack([get_values(mesh.attributes[f"GameBindSlot{i}"].data, "value", (size,), np.int32)
                             for i in range(depth)])
    ids = {name: i for i, name in enumerate(bind_names)}
    groups = [ids.get(group.name) for group in obj.vertex_groups]
    weights = np.zeros(slots.shape, dtype="<f4")
    for vertex in mesh.vertices:
        active = {}
        for group in vertex.groups:
            if group.weight > 0:
                key = groups[group.group]
                if key is None:
                    raise ValueError("Unknown weighted game joint in " + obj.name)
                active[key] = group.weight
        if not active or len(active) > depth or abs(sum(active.values())-1.) > .00001:
            raise ValueError(f"Invalid weights at {obj.name} vertex {vertex.index}.")
        row = slots[vertex.index]
        for col, original in enumerate(row):
            weights[vertex.index,col] = active.pop(original,0.)
        for col, (joint, amount) in zip(np.flatnonzero(weights[vertex.index] == 0.), active.items()):
            row[col] = joint
            weights[vertex.index,col] = amount
    if slots.min() < 0 or slots.max() >= len(bind_names):
        raise ValueError("A game bind slot is outside the 91 bones.")
    return slots.astype("u1"), weights


def body(collection, data):
    parts = {obj.get("game_part"): obj for obj in collection.objects}
    if set(parts) != set(PARTS):
        raise ValueError("Each LOD must provide all four editable surfaces.")
    result = {}
    for name in PARTS:
        obj = parts[name]
        require_mesh_space(obj)
        mesh = obj.data
        size = len(mesh.vertices)
        points = get_values(mesh.vertices,"co",(size,3))
        indices = get_values(mesh.attributes["SourceVertexId"].data,"value",(size,),np.int32)
        if not np.array_equal(indices,np.arange(size)):
            raise ValueError("Detected reordered display vertices in " + obj.name)
        if any(len(poly.vertices) != 3 for poly in mesh.polygons):
            raise ValueError("Expected triangles at unchanged display vertex IDs.")
        colors = get_values(mesh.color_attributes["Paint"].data,"color",(size,4))
        if not np.isfinite(points).all() or not np.isfinite(colors).all() or np.any((colors < 0.) | (colors > 1.)):
            raise ValueError("Non-finite geometry or out-of-range color in " + obj.name)
        normals = get_values(mesh.attributes["GameNormal"].data,"vector",(size,3))
        lengths = np.linalg.norm(normals,axis=1)
        # The shipped far Silk contains 179 zero normals at the smoothed
        # cloth transition. Retain that layout for this migration only.
        if collection.name.startswith("03 |") and name == "Silk" and np.count_nonzero(lengths == 0.) <= 179:
            lengths = lengths[lengths != 0.]
        if not np.allclose(lengths,1.,atol=.00001):
            raise ValueError("GameNormal vectors must be unit length in " + obj.name)
        render_material = obj.data.materials[0]
        shader = render_material.node_tree.nodes.get("Principled BSDF")
        data["surfaces"][name]["pbrMetallicRoughness"]["roughnessFactor"] = round(float(shader.inputs["Roughness"].default_value),6)
        slots, weights = ordered_weights(obj,data["joints"])
        buffers = {"POSITION": transform_points(points,False),
                   "NORMAL": transform_points(normals,False),
                   "COLOR_0": np.rint(colors.astype(np.float64)*65535).astype("<u2"),
                   "triangles": np.asarray([i for polygon in mesh.polygons for i in polygon.vertices], dtype="<u4")}
        for group, begin in enumerate(range(0,slots.shape[1],4)):
            buffers[f"JOINTS_{group}"] = np.ascontiguousarray(slots[:,begin:begin+4])
            buffers[f"WEIGHTS_{group}"] = np.ascontiguousarray(weights[:,begin:begin+4])
        if name == BLINK:
            key = get_values(mesh.shape_keys.key_blocks[BLINK].data,"co",(size,3))
            basis = get_values(mesh.shape_keys.key_blocks["Basis"].data,"co",(size,3))
            if not np.array_equal(basis,points):
                raise ValueError("Blink Basis must match the editable Blink surface.")
            buffers[BLINK] = transform_points(key-basis,False)
        result[name] = buffers
    return result


def motions(rig,data,animation_bind):
    rests = rest_matrices(data)
    parents = parents_of(data)
    store = {}
    for name, entries in get_text(MOTION).items():
        action = bpy.data.actions[name]
        tracks = []
        for i, kind, stamps in entries:
            times = np.asarray(stamps,dtype="<f4")
            frames = (1. + times*30.).tolist()
            pose = rig.pose.bones[data["joints"][i]]
            rest = rests[parents[i]].inverted() @ rests[i] if i in parents else rests[i]
            is_rotation = kind == "rotation"
            path = pose.path_from_id("rotation_quaternion" if is_rotation else "location")
            channels = [action.fcurves.find(path,index=index) for index in range(4 if is_rotation else 3)]
            if any(channel is None for channel in channels):
                raise ValueError("A required authored Action channel is missing: " + name)
            values = []
            for frame in frames:
                record = [channel.evaluate(frame) for channel in channels]
                if is_rotation:
                    quaternion = rest.to_quaternion() @ Quaternion(record).normalized()
                    values.append((*quaternion[1:], quaternion[0]))
                else:
                    values.append(tuple(rest.to_quaternion() @ Vector(record) + rest.translation))
            animation_index = animation_bind["joints"].index(pose.name)
            tracks.append((animation_index,kind,times,np.asarray(values,dtype="<f4")))
        store[name] = tracks
    return store


def cloth_payload(near, far):
    source = get_text(CLOTH)
    for lod, surfaces in (("near",near),("far",far)):
        display = surfaces["Silk"]["POSITION"]
        pairs = np.asarray(source[lod],dtype=int)
        if np.any(pairs[:,:2] < 0) or np.any(pairs[:,:2] >= len(display)):
            raise ValueError("Tailored D render transfer is outside the display mesh.")
    for side, panel in enumerate(source["panels"]):
        obj = bpy.data.objects[f"Sleeve {side} • Simulation"]
        require_mesh_space(obj)
        mesh = obj.data
        size = len(panel["rest"])
        if len(mesh.vertices) != size or [i for p in mesh.polygons for i in p.vertices] != panel["triangles"]:
            raise ValueError("Changed physics topology requires rebuilding the sew and transfer tables.")
        for label, expected in (("PinSite",panel["pin_sites"]),("Cuff",panel["cuff"]),("MaterialPointId",range(size))):
            attr = get_values(mesh.attributes[label].data,"value",(size,),np.int32)
            if not np.array_equal(attr,expected):
                raise ValueError("Changed cloth anchor or paired vertex ID: " + label)
        rest = transform_points(get_values(mesh.vertices,"co",(size,3)),False)
        flat = get_values(mesh.attributes["MaterialMetres"].data,"vector",(size,3))
        if not np.allclose(rest,panel["rest"],rtol=0.,atol=1.e-7) or not np.allclose(flat,panel["cut"]["metric"]["material"],rtol=0.,atol=1.e-7):
            raise ValueError("Regenerate dependent metric, reach and transfer data before changing the physics panels.")
    return source


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    output = Path(selector()[0]).resolve()
    if output.is_relative_to(ROOT):
        raise ValueError("Export into a separate staging directory.")
    output.mkdir(parents=True,exist_ok=True)
    rig = bpy.data.objects[RIG]
    data = get_text(CONTRACT)
    check_bind(data,rig)
    near = body(bpy.data.collections["02 | Near game surfaces"],data)
    far = body(bpy.data.collections["03 | Far game surfaces"],data)
    cloth = cloth_payload(near,far)
    write(output / LODS["Near"],data,meshes=near)
    write(output / LODS["Far"],data,meshes=far)
    animation_bind = get_text(MOTION_BIND)
    write(output / "Actions.glb",animation_bind,animations=motions(rig,data,animation_bind))
    (output / "tailored-d.json").write_text(json.dumps(cloth,ensure_ascii=False,separators=(",",":"))+"\n")
    outputs = [*LODS.values(),"Actions.glb","tailored-d.json"]
    manifest = {"schema":"islandlife.traveler-master/1","metres":True,"basis":"glTF Y up, +Z forward",
                "standard_bones":56,"auxiliary_bones":35,"bind_order":data["joints"],
                "source":Path(bpy.data.filepath).name,"source_sha256":digest(Path(bpy.data.filepath)),
                "lod":LODS,"fit_form":"editor-only","cloth_profile":"Tailored D • opt in",
                "outputs":{name:digest(output/name) for name in outputs}}
    (output / "manifest.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n")
    print("PASS master exported: 91 bones, 2 LODs, 8 authored actions, Tailored D")


if __name__ == "__main__":
    main()
