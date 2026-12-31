"""Run with Blender 4.3 in background mode. The source is the Traveler sleeve cage."""
import argparse
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

parser = argparse.ArgumentParser()
parser.add_argument("--profile", type=Path, required=True)
parser.add_argument("--pose", type=Path, required=True)
parser.add_argument("--out", type=Path, required=True)
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
profile = json.loads(args.profile.read_text())["regions"]
points = profile["sleeve_pockets"]["points"]
underarm = profile["sleeve_underarm"]["points"]
frames = [json.loads(row) for row in args.pose.read_text().splitlines()]
poses = {r["side"]: r for r in frames if isinstance(r, dict) and r.get("tick") == 93}
span = 6
depth = 8
args.out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 60
scene.frame_end = 140
scene.gravity = (0, 0, -9.81)

def to_blender(point):
    x, y, z = point
    return Vector((-z, -x, y))

def mesh_geometry(side):
    panel = points[side*span*depth:(side+1)*span*depth]
    verts = []
    ids = {}
    faces = []
    for layer in range(2):
        for row in range(depth):
            for col in range(span):
                index = row*span+col
                if layer and row == depth-1:
                    ids[layer,index] = ids[0,index]
                    continue
                pos = to_blender(panel[index][1:4])
                pos.y += (.013 if layer else -.013)*math.sin(math.pi*(row+.5)/depth)
                ids[layer,index] = len(verts)
                verts.append(pos)
        for row in range(depth-1):
            for col in range(span-1):
                i = row*span+col
                face = [ids[layer,i], ids[layer,i+1], ids[layer,i+span+1], ids[layer,i+span]]
                faces.append(face if layer else face[::-1])
    for row in range(depth-2):
        i = row*span+span-1
        faces.append((ids[0,i],ids[1,i],ids[1,i+span],ids[0,i+span]))
    i=(depth-2)*span+span-1
    faces.append((ids[0,i],ids[1,i],ids[0,i+span]))
    return verts, faces, ids

def material(name, rgb):
    item = bpy.data.materials.new(name)
    item.diffuse_color = (*rgb, 1)
    return item

def create_panel(side, shared, shift):
    vertices, faces, ids = mesh_geometry(side)
    name = ("shared seam" if shared else "two cuff supports")+(" left" if side==0 else " right")
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj=bpy.data.objects.new(name,mesh)
    scene.collection.objects.link(obj)
    obj.location.x=shift
    obj.data.materials.append(material(name,(.19,.58,.73) if shared else (.83,.54,.28)))
    group=obj.vertex_groups.new(name="Seam and cuff")
    pose=poses[side]
    support_a=Vector(pose["pins"][side*span])
    support_b=Vector(pose["pins"][side*span+span-1])
    if shared:
        net_index=side*45+13
        offset=Vector(points[side*span*depth][1:4])-Vector(underarm[net_index][1:4])
        offset.z=0.
        support_a=Vector(pose["net"][net_index])+offset
    for c, target in ((0,support_a),(span-1,support_b)):
        corners=[ids[0,c],ids[1,c]]
        group.add(corners, 1.0, "REPLACE")
        then=to_blender(points[side*span*depth+c][1:4])
        pivot=bpy.data.objects.new(name+f" support {c}",None)
        scene.collection.objects.link(pivot)
        pivot.empty_display_size=.04
        pivot.location=then+Vector((shift,0,0))
        pivot.keyframe_insert(data_path="location",frame=1)
        cloth_hook=obj.modifiers.new(name+" hook "+str(c),"HOOK")
        cloth_hook.object=pivot
        cloth_hook.vertex_indices_set(corners)
        bpy.context.view_layer.update()
        cloth_hook.matrix_inverse=pivot.matrix_world.inverted() @ obj.matrix_world
        pivot.location=to_blender(target)+Vector((shift,0,0))
        pivot.keyframe_insert(data_path="location",frame=25)
        pivot.keyframe_insert(data_path="location",frame=103)
        pivot.location=then+Vector((shift,0,0))
        pivot.keyframe_insert(data_path="location",frame=140)
    cloth=obj.modifiers.new("Native Cloth","CLOTH")
    cloth.settings.quality=8
    cloth.settings.mass=.15
    cloth.settings.tension_stiffness=20
    cloth.settings.compression_stiffness=12
    cloth.settings.shear_stiffness=15
    cloth.settings.bending_stiffness=.18
    cloth.settings.air_damping=4
    cloth.settings.vertex_group_mass=group.name
    cloth.settings.pin_stiffness=1.
    cloth.collision_settings.use_collision=False
    cloth.point_cache.frame_start=1
    cloth.point_cache.frame_end=140
    return obj,[ids[0,(depth-1)*span+c] for c in range(span)],to_blender(pose["line"][side*9+2])

panels=[create_panel(side,new,(side*2+int(new))*1.0) for side in range(2) for new in (False, True)]
metrics=[]
for frame in range(1,141):
    scene.frame_set(frame)
    graph=bpy.context.evaluated_depsgraph_get()
    if frame in (25,60,95,103,125,140):
        for obj,hem,root in panels:
            ev=obj.evaluated_get(graph)
            vertices=ev.data.vertices
            mean=sum((vertices[i].co for i in hem),Vector())/len(hem)
            rear=mean.x-root.x
            fall=root.z-mean.z
            metrics.append(dict(frame=frame, model=obj.name, rear_m=rear, drop_m=fall, angle_deg=math.degrees(math.atan2(rear,fall))))

scene.frame_set(103)
graph=bpy.context.evaluated_depsgraph_get()
collection=bpy.data.collections.new("Held pose - Native Cloth samples")
scene.collection.children.link(collection)
for obj, _, _ in panels:
    result=bpy.data.meshes.new_from_object(obj.evaluated_get(graph))
    sample=bpy.data.objects.new(obj.name+" held",result)
    collection.objects.link(sample)
    sample.matrix_world=obj.matrix_world.copy()
    obj.hide_set(True)
    obj.hide_render=True
(args.out/"blender-gravity.json").write_text(json.dumps(metrics,indent=2))
bpy.ops.wm.save_as_mainfile(filepath=str(args.out/"Traveler-Sleeve-Gravity-Reference.blend"))
