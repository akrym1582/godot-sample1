"""Editable Blender authoring companion for the live pocket geometry.

Usage: blender -b --factory-startup -P cuff_blender.py -- OUTPUT BASE CANDIDATE...
The scene includes each fitted middle surface and its separate spread metric.
"""
import json
from pathlib import Path
import sys

import bpy
import numpy as np


def blender_xyz(point):
    x,y,z=point
    return (x,-z,y)


def group(obj,name,ids):
    if ids:
        obj.vertex_groups.new(name=name).add(list(ids),1.,'REPLACE')


def sleeve(collection, panel, side, kind, offset):
    cut=panel["cut"]
    metric=cut["metric"]
    positions=np.array(panel["rest"])+np.array(cut["offset"])
    if kind=="Material":
        positions=np.array(metric["material"])
    faces=np.asarray(panel["triangles"]).reshape(-1,3)
    mesh=bpy.data.meshes.new(f'{collection.name} {side} {kind}')
    mesh.from_pydata([blender_xyz(q) for q in positions],[],faces.tolist())
    obj=bpy.data.objects.new(mesh.name,mesh)
    collection.objects.link(obj)
    obj.location=offset
    group(obj,"Sodetsuke pinned",np.flatnonzero(np.array(panel["pin_sites"])>=0).tolist())
    group(obj,"Sodeguchi open rim",np.flatnonzero(panel["cuff"]).tolist())
    group(obj,"Facing supports",cut["crown"])
    ids=mesh.attributes.new('Native site', 'INT', 'POINT')
    ids.data.foreach_set('value',panel['native_sites'])
    obj['design_space']=kind
    for face in mesh.polygons:
        face.use_smooth=True
    return obj


def main():
    args=sys.argv[sys.argv.index("--")+1:]
    output=Path(args[0])
    scene=bpy.context.scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj,do_unlink=True)
    scene.unit_settings.system='METRIC'
    for column, file in enumerate(args[1:]):
        file=Path(file)
        data=json.loads(file.read_text())
        coll=bpy.data.collections.new(file.stem)
        scene.collection.children.link(coll)
        coll["cut_recipe"]=json.dumps(data.get("cut_revision",{"method":"D reference"}))
        for side,panel in zip("LR",data["panels"]):
            sleeve(coll,panel,side,"Worn",(column*1.8,0,0))
            sleeve(coll,panel,side,"Material",(column*1.8,1.2,0))
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(output.resolve()),compress=True)


if __name__=="__main__":
    main()
