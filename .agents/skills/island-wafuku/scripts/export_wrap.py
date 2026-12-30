"""Run inside the generated rest study, never a posed snapshot."""
import bpy
import json
from pathlib import Path

panel = bpy.data.objects["Cloth.Migoro"]
assert panel["bind_pattern"] and len(panel.data.vertices)==147
points = []
for name in ("Cloth.Migoro","Cloth.Himo.L","Cloth.Himo.R"):
    obj = bpy.data.objects[name]
    for v in obj.data.vertices:
        x,y,z = obj.matrix_world @ v.co
        points.append([x,z,-y])
assert len(points)==161
file = Path(bpy.path.abspath("//")) / "wrap_edit.json"
with file.open("x") as stream:
    json.dump(points,stream)
