"""Exact 91-bone Traveler authoring contract. Blender Z-up, glTF Y-up."""
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix
import numpy as np

from build import BODY, ROOT, accessor
from prepare import read_glb, write_glb

AXES = np.array([[1., 0., 0.], [0., 0., -1.], [0., 1., 0.]])
CONVERT = Matrix(AXES.tolist()).to_4x4()
LODS = {"Near": "Traveler.glb", "Far": "TravelFar.glb"}
PARTS = ("Silk", "Locks", "Skin", "Blink")
BLINK = "Blink"
RIG = "Traveler • Game Rig 91"
CONTRACT = "Traveler • Bind contract"
CLOTH = "Traveler • Tailored D contract"
MOTION = "Traveler • Authored animation contract"
MOTION_BIND = "Traveler • Authored animation seed skeleton"


def put_text(name, data):
    bpy.data.texts.new(name).write(json.dumps(data, ensure_ascii=False, separators=(",", ":")))


def get_text(name):
    return json.loads(bpy.data.texts[name].as_string())


def folder(name, parent=None):
    result = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(result)
    return result


def selector():
    return sys.argv[sys.argv.index("--") + 1:]


def read(path):
    return read_glb(Path(path))


def contract(doc, payload):
    skin, = doc["skins"]
    nodes = doc["nodes"]
    slots = {node: i for i, node in enumerate(skin["joints"])}
    bones = []
    for index in skin["joints"]:
        bone = nodes[index].copy()
        if "children" in bone:
            bone["children"] = [slots[child] for child in bone["children"]]
        bones.append(bone)
    return {
        "joints": [nodes[i]["name"] for i in skin["joints"]],
        "nodes": bones,
        "root": slots[skin["skeleton"]],
        "inverse_binds": accessor(doc, payload, skin["inverseBindMatrices"]).tolist(),
        "surfaces": {node["name"]: doc["materials"][doc["meshes"][node["mesh"]]["primitives"][0]["material"]]
                     for node in nodes if "mesh" in node},
    }


def rest_matrices(data):
    return [Matrix(np.asarray(row).reshape(4, 4).T.tolist()).inverted()
            for row in data["inverse_binds"]]


def parents_of(data):
    return {child: i for i, node in enumerate(data["nodes"]) for child in node.get("children", [])}


def write(path, data, meshes=None, animations=None):
    doc = {"asset": {"version": "2.0"}, "scene": 0,
           "scenes": [{"nodes": [data["root"]]}], "nodes": list(data["nodes"]),
           "accessors": [], "bufferViews": [], "buffers": []}
    payload = bytearray()

    def append(values, component, kind, normalized=False, bounds=False):
        offset = len(payload)
        payload.extend(values.tobytes())
        payload.extend(bytes(-len(payload) % 4))
        view = len(doc["bufferViews"])
        doc["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": values.nbytes})
        index = len(doc["accessors"])
        entry = {"bufferView": view, "componentType": component, "type": kind, "count": len(values)}
        if normalized:
            entry["normalized"] = True
        if bounds:
            entry.update(min=values.min(0).tolist(), max=values.max(0).tolist())
        doc["accessors"].append(entry)
        return index

    doc["skins"] = [{"joints": list(range(91)), "skeleton": data["root"],
                     "inverseBindMatrices": append(np.asarray(data["inverse_binds"], dtype="<f4"), 5126, "MAT4")}]
    if meshes is not None:
        doc["meshes"] = []
        doc["materials"] = []
        for part, buffers in meshes.items():
            index = len(doc["meshes"])
            doc["scenes"][0]["nodes"].append(len(doc["nodes"]))
            doc["nodes"].append({"name": part, "mesh": index, "skin": 0})
            ordered = {"POSITION": (5126, "VEC3"), "NORMAL": (5126, "VEC3"),
                       "COLOR_0": (5123, "VEC4"), "JOINTS_0": (5121, "VEC4"),
                       "WEIGHTS_0": (5126, "VEC4"), "JOINTS_1": (5121, "VEC4"),
                       "WEIGHTS_1": (5126, "VEC4")}
            attributes = {key: append(buffers[key], *spec, normalized=key == "COLOR_0",
                                      bounds=key == "POSITION")
                          for key, spec in ordered.items() if key in buffers}
            primitive = {"attributes": attributes,
                         "indices": append(buffers["triangles"], 5125, "SCALAR"),
                         "material": index}
            mesh = {"name": part, "primitives": [primitive]}
            if part == BLINK:
                mesh.update(weights=[0.0], extras={"targetNames": [BLINK]})
                primitive["targets"] = [{"POSITION": append(buffers[BLINK], 5126, "VEC3", bounds=True)}]
            doc["meshes"].append(mesh)
            doc["materials"].append(data["surfaces"][part])
    if animations is not None:
        doc["animations"] = []
        for name, tracks in animations.items():
            samplers, channels = [], []
            for bone, path_name, times, values in tracks:
                i = len(samplers)
                samplers.append({"input": append(times, 5126, "SCALAR", bounds=True),
                                 "output": append(values, 5126, "VEC4" if path_name == "rotation" else "VEC3"),
                                 "interpolation": "LINEAR"})
                channels.append({"sampler": i, "target": {"node": bone, "path": path_name}})
            doc["animations"].append({"name": name, "channels": channels, "samplers": samplers})
    doc["buffers"].append({"byteLength": len(payload)})
    write_glb(path, doc, payload)


def transform_points(values, to_blender):
    return np.ascontiguousarray(values @ (AXES.T if to_blender else AXES), dtype="<f4")


def get_values(source, key, shape, dtype=np.float32):
    result = np.empty(shape, dtype=dtype)
    source.foreach_get(key, result.ravel())
    return result
