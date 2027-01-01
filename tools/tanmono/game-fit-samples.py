"""Capture two real poses of the canonical Blender master for tailoring."""
from pathlib import Path
import json
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
import numpy as np


def points(obj):
    return np.asarray([v.co[:] for v in obj.data.vertices])


def tris(obj):
    obj.data.calc_loop_triangles()
    return np.asarray([t.vertices[:] for t in obj.data.loop_triangles])


def section_trace(body, segments, bend, turn):
    """Follow the outside elbow in straight legs and a ray-sampled arc."""
    a, elbow, wrist = (Vector(v) for v in segments)
    u, v = (elbow-a).normalized(), (wrist-elbow).normalized()
    normal = (-v + u*u.dot(v)).normalized()
    axis = u.cross(v).normalized()
    sweep = u.angle(v)
    stations = []
    for dist in np.linspace(.11,.018,7):
        stations.append((elbow-u*dist,normal,u))
    for angle in np.linspace(0,sweep,15):
        q = Quaternion(axis,float(angle))
        stations.append((elbow,q@normal,q@u))
    for dist in np.linspace(.018,.11,7):
        station_axis = Quaternion(axis,sweep)@normal
        stations.append((elbow+v*dist,station_axis,v))
    path = []
    for center, radial, tangent in stations:
        ray = Quaternion(tangent,turn)@radial
        hit, _, _, _ = body.ray_cast(center+ray*.10,-ray,.128)
        if hit is not None:
            path.append(tuple(hit+ray*.004))
    reach = sum(np.linalg.norm(np.subtract(x,y)) for x,y in zip(path,path[1:]))
    return {"flex_deg": bend,"offset_deg": math.degrees(turn),"hits": len(path),
            "stations": len(stations),"length_mm": reach*1000,"curve": path}


def main():
    out = Path(sys.argv[sys.argv.index("--")+1])
    objects = bpy.data.collections["02 | Near game surfaces"].objects
    parts = {ob["game_part"]: ob for ob in objects}
    rig = bpy.data.objects["Traveler • Game Rig 91"]
    bodies = [ob for ob in bpy.context.scene.objects if ob.name.startswith("00 | Fit form")]
    form, = bodies
    bpy.data.collections["04 | Closed fit form (measurement only)"].hide_viewport = False
    form.hide_set(False)
    data = {}
    report = {}
    for pose in ("stand","bend"):
        for side in ("Left","Right"):
            fore = rig.pose.bones[side+"LowerArm"]
            fore.matrix_basis = Matrix.Identity(4)
        bpy.context.view_layer.update()
        if pose == "bend":
            for side in ("Left","Right"):
                shoulder, fore, hand = [rig.pose.bones[side+n] for n in ("UpperArm","LowerArm","Hand")]
                upper = (fore.head-shoulder.head).normalized()
                current = (hand.head-fore.head).normalized()
                forward = Vector((0.,-1.,0.))
                desired = (forward-upper*upper.dot(forward)).normalized()
                delta = current.rotation_difference(desired).to_matrix().to_4x4()
                fore.matrix = Matrix.Translation(fore.head)@delta@Matrix.Translation(-fore.head)@fore.matrix
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        evaluated = form.evaluated_get(dg)
        xyz, faces = points(evaluated), tris(evaluated)
        data[f"form_{pose}"] = xyz
        data["form_faces"] = faces
        tree = BVHTree.FromPolygons(xyz.tolist(),faces.tolist(),all_triangles=True)
        for name in ["Silk","Skin"]:
            ob = parts[name].evaluated_get(dg)
            data[f"{name}_{pose}"] = points(ob)
            data[f"{name}_faces"] = tris(ob)
        report[pose] = {}
        for side in ("Left","Right"):
            chain = [rig.pose.bones[side+n].head[:] for n in ("UpperArm","LowerArm","Hand")]
            vectors = np.diff(chain,axis=0)
            bend = math.degrees(Vector(vectors[0]).angle(Vector(vectors[1])))
            lanes = [section_trace(tree,chain,bend,math.radians(turn)) for turn in (-35,0,35)]
            print(pose,side,[(round(row["length_mm"],1),row["hits"]) for row in lanes],flush=True)
            report[pose][side] = lanes
            data[f"{side}_{pose}"] = chain
        data[f"bone_{pose}"] = np.array([np.array(b.matrix) for b in rig.pose.bones])
    data["names"] = list(rig.pose.bones.keys())
    np.savez_compressed(out/"poses.npz",**data)
    (out/"elbow.json").write_text(json.dumps(report,indent=2)+"\n")


if __name__ == "__main__":
    main()
