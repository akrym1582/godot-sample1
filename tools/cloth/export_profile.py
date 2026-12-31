"""Bake checked Cloth Profile v1 JSON from the named Blender proxy collections."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import sys

import bpy

ROOT = Path(__file__).resolve().parents[2]
CONTRACT = json.loads((ROOT / "avatar/cloth/contract.json").read_text(encoding="utf-8"))
GROUPS = ("Anchor", "Free", "Support", "Drape")


def finite(value, low, high, field):
    if type(value) not in (int, float) or not math.isfinite(value) or not low <= value <= high:
        raise ValueError(f"{field}: expected a finite number in [{low}, {high}]")
    return value


def attribute(mesh, name, domain, kind):
    attr = mesh.attributes.get(name)
    if not attr or attr.domain != domain or attr.data_type != kind:
        raise ValueError(f"{mesh.name}: missing {domain} {kind} attribute {name}")
    return attr.data


def by_id(values, count, field):
    if sorted(values) != list(range(count)):
        raise ValueError(f"{field}: IDs must cover 0..{count - 1} exactly")
    return sorted(range(count), key=values.__getitem__)


def region(obj, spec):
    if obj.type != "MESH" or obj.modifiers or not obj.matrix_world.is_identity:
        raise ValueError(f"{obj.name}: use an unmodified mesh at identity; edit its points in Edit Mode")
    mesh = obj.data
    if len(mesh.vertices) != spec["points"] or len(mesh.edges) != spec["links"] or mesh.polygons:
        raise ValueError(f"{obj.name}: proxy geometry does not match the solver topology")
    ids = [v.value for v in attribute(mesh, "proxy_id", "POINT", "INT")]
    vertex_order = by_id(ids, spec["points"], f"{obj.name}.proxy_id")
    group_ids = {name: obj.vertex_groups[name].index for name in GROUPS}
    points = []
    for index in vertex_order:
        v = mesh.vertices[index]
        weights = {item.group: item.weight for item in v.groups}
        pin, free, support, drape = [finite(weights.get(group_ids[name], 0), 0, 1, f"{obj.name}.{name}")
                                     for name in GROUPS]
        if abs(pin + free - 1) > 1e-5:
            raise ValueError(f"{obj.name}: Anchor and Free must complement each other at point {ids[index]}")
        if drape and (obj["proxy_id"] != "sleeve_pockets" or pin < .999):
            raise ValueError(f"{obj.name}: Drape is reserved for the sewn sleeve edge")
        xyz = [finite(float(q), -2, 2, f"{obj.name}.point") for q in (v.co.x, v.co.z, -v.co.y)]
        points.append([ids[index], *xyz, pin, free, support, drape])

    order = [item.value for item in attribute(mesh, "constraint_id", "EDGE", "INT")]
    starts = attribute(mesh, "from_id", "EDGE", "INT")
    stiffness = attribute(mesh, "stiffness", "EDGE", "FLOAT")
    links = []
    for index in by_id(order, spec["links"], f"{obj.name}.constraint_id"):
        a, b = [ids[i] for i in mesh.edges[index].vertices]
        start = starts[index].value
        if start not in (a, b):
            raise ValueError(f"{obj.name}: invalid constraint origin at edge {order[index]}")
        end = b if start == a else a
        if math.dist(points[start][1:4], points[end][1:4]) < 1e-5:
            raise ValueError(f"{obj.name}: collapsed constraint at edge {order[index]}")
        links.append([start, end, finite(stiffness[index].value, .001, 1, f"{obj.name}.stiffness")])
    parts = [str(len(points)), *(str(p[0]) for p in points if p[4] > .999), "|",
             *(f"{a}:{b}" for a, b, k in links)]
    topology = hashlib.sha256(";".join(parts).encode()).hexdigest()
    if topology != spec["topology"]:
        raise ValueError(f"{obj.name}: fixed sewing points or constraint correspondence changed")
    material = {name: finite(obj.get(name), lo, hi, f"{obj.name}.{name}")
                for name, (_, lo, hi) in spec["material"].items()}
    return {"topology": topology, "points": points, "links": links, "material": material}


def profile(collection):
    name = collection["cloth_profile"]
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name):
        raise ValueError(f"{collection.name}: invalid profile ID")
    if collection.get("schema") != CONTRACT["schema"] or collection.get("binding") != CONTRACT["binding"]:
        raise ValueError(f"{name}: unsupported schema or solver binding")
    if json.loads(collection["collision_roles"]) != CONTRACT["colliders"]:
        raise ValueError(f"{name}: collider roles do not match the solver binding")
    label = collection.get("label")
    if not isinstance(label, str) or not label.strip() or len(label) > 60:
        raise ValueError(f"{name}: invalid display label")
    objects = {obj.get("proxy_id"): obj for obj in collection.objects}
    if set(objects) != set(CONTRACT["regions"]) or len(objects) != len(collection.objects):
        raise ValueError(f"{name}: expected one named mesh for each solver proxy")
    data = {"schema": CONTRACT["schema"], "binding": CONTRACT["binding"], "unit": CONTRACT["unit"],
            "axes": CONTRACT["axes"], "id": name, "label": label, "colliders": CONTRACT["colliders"],
            "regions": {key: region(objects[key], spec) for key,spec in CONTRACT["regions"].items()}}
    if "sleeve_solver" in collection:
        mode = collection["sleeve_solver"]
        if mode not in ("fitted", "inertial", "woven", "woven-shaped"):
            raise ValueError(f"{name}: unsupported sleeve solver")
        data["sleeve_solver"] = mode
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    units = bpy.context.scene.unit_settings
    if units.system != "METRIC" or units.scale_length != 1 or bpy.data.libraries:
        raise ValueError("Expected local Blender data with 1 Blender unit = 1 metre")
    profiles = [profile(c) for c in bpy.data.collections if "cloth_profile" in c]
    if not profiles or len({p["id"] for p in profiles}) != len(profiles):
        raise ValueError("The scene needs uniquely named cloth profiles")
    args.output.mkdir(parents=True, exist_ok=True)
    for data in sorted(profiles,key=lambda p:p["id"]):
        path = args.output / (data["id"] + ".json")
        path.write_text(json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",",":"))+"\n",
                        encoding="utf-8")
        print(f"PROFILE {data['id']} {hashlib.sha256(path.read_bytes()).hexdigest()}")


if __name__ == "__main__":
    main()
