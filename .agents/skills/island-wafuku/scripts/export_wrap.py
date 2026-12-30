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

def selected(obj,name):
    group=obj.vertex_groups[name]
    return sorted(v.index for v in obj.data.vertices if any(g.group==group.index and g.weight>.5 for g in v.groups))


guides={"stitches":selected(panel,"Sodetsuke.L")+selected(panel,"Sodetsuke.R")}
for name,width in [('Tube',24),('Pocket.L',6),('Pocket.R',6)]:
    obj=bpy.data.objects["Cloth."+name]
    assert selected(obj,'WaistPin' if width==24 else 'SeamPin')==list(range(width))
    base=obj.data.attributes["Unedited"]
    soft=obj.vertex_groups["SoftPin"].index
    guides[name]={}
    for v in obj.data.vertices:
        x,y,z=obj.matrix_world @ v.co
        delta=[round(a-b,7) for a,b in zip((x,z,-y),base.data[v.index].vector)]
        weight=next((g.weight for g in v.groups if g.group==soft),0.)
        if any(delta) or weight:
            guides[name][v.index]=delta+[1. if v.index<width else weight]
with file.with_name("guide_edit.json").open("x") as stream:
    json.dump(guides,stream,indent=2)
