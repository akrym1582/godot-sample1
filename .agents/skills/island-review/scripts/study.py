"""Run in a fresh background Blender process only."""
import argparse
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
for module in ("body", "face", "wafuku"):
    sys.path.insert(0, str(ROOT / ("island-"+module) / "scripts"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from geometry import topology, profile
from body import body
from face import face
from wafuku import dress


def options():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--source",type=Path,help="Existing GLB or glTF")
    parser.add_argument("--outfit",choices=["base","yukata","hakama","haori"],default="yukata")
    parser.add_argument("--transparent", action="store_true")
    parser.add_argument("--clay", action="store_true")
    parser.add_argument("--frames", type=int, nargs="+")
    parser.add_argument("--views",action="store_true")
    parser.add_argument("--pair",action="append",default=[],help="ObjectA,ObjectB")
    parser.add_argument("--frame",type=int)
    parser.add_argument("--focus",help="mesh name for close-up")
    parser.add_argument("--min-bones",type=int,default=0)
    for key,default,low,high in [
        ("height",1.65,1,2.2),("heads",6,5,7.5),("shoulder",.12,.105,.15),
        ("jaw",1,.8,1.2),("spacing",.16,.135,.185),("nose",1,.3,1.5),
        ("smile",.018,-.025,.045),("sleeve",.25,.16,.46)]:
        parser.add_argument("--"+key,type=float,default=default)
        parser.set_defaults(**{"range_"+key:(low,high)})
    p = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    for key,(low,high) in [(k[6:],v) for k,v in vars(p).items() if k.startswith("range_")]:
        if not low <= getattr(p,key) <= high:
            parser.error(f"{key} must be in [{low},{high}]")
    if p.frames and (p.frame is not None or not p.source):
        parser.error("--frames requires --source and excludes --frame")
    if (p.transparent or p.clay) and not p.views:
        parser.error("Use --views with --transparent or --clay")
    return p


def inspect(scene,p):
    deps = bpy.context.evaluated_depsgraph_get()
    boxes, stats, trees = {}, {}, {}
    targets = set(",".join(p.pair).split(","))
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        evaluated = obj.evaluated_get(deps)
        data = evaluated.to_mesh()
        verts = [evaluated.matrix_world @ v.co for v in data.vertices]
        if not verts or not data.polygons or not all(math.isfinite(x) for v in verts for x in v):
            raise ValueError(obj.name)
        boxes[obj.name] = [Vector([f(c) for c in zip(*verts)]) for f in (min,max)]
        stats[obj.name] = dict(bounds=[list(v) for v in boxes[obj.name]],
                               triangles=sum(len(poly.vertices)-2 for poly in data.polygons),
                               tiny_faces=sum(poly.area<1e-12 for poly in data.polygons))
        stats[obj.name]["topology"] = topology(data)
        if obj.name in targets or obj.name == "Head":
            trees[obj.name] = BVHTree.FromPolygons(verts,[list(poly.vertices) for poly in data.polygons])
        if obj.name == "Head":
            stats[obj.name]["midline_depth"] = profile(trees[obj.name], boxes[obj.name])
        evaluated.to_mesh_clear()
    if not boxes:
        raise ValueError("No visible geometry")
    pairs = {}
    for pair in p.pair:
        a,b = pair.split(",")
        hits = trees[a].overlap(trees[b])
        pairs[pair] = dict(face_pairs=len(hits),sample=hits[:12])
    bones = {o.name:len(o.data.bones) for o in scene.objects if o.type=="ARMATURE"}
    report = dict(blender=bpy.app.version_string,frame=scene.frame_current,meshes=stats,
                  triangles=sum(m["triangles"] for m in stats.values()),bones=bones,
                  intersections=pairs,actions=[a.name for a in bpy.data.actions],
                  args={k:str(v) for k,v in vars(p).items() if not k.startswith("range_")})
    (p.out/"report.json").write_text(json.dumps(report,indent=2,ensure_ascii=False),encoding="utf8")
    if max(bones.values(),default=0)<p.min_bones:
        raise ValueError("Armature below requested bone count")
    if not p.source:
        assert abs(max(b[1].z for b in boxes.values())-p.height)<.0001
        assert abs(min(b[0].z for b in boxes.values()))<.0001
    return boxes


def views(scene,p,boxes):
    scene.render.engine = "CYCLES"
    scene.render.film_transparent = p.transparent
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    if p.clay:
        clay = bpy.data.materials.new("Inspection Clay")
        clay.diffuse_color = (.58,.56,.52,1)
        bpy.context.view_layer.material_override = clay
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.render.resolution_x = scene.render.resolution_y = 512
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (.32,.34,.38)
    for direction,power in [((3,-5,5),2.4),((-3,2,3),1.7)]:
        bpy.ops.object.light_add(type="SUN")
        light = bpy.context.object
        light.data.energy = power
        light.data.angle = .3
        light.rotation_euler = Vector(direction).to_track_quat("Z","Y").to_euler()
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    cam.data.type = "ORTHO"
    def shoot(prefix,bounds,angles):
        low,high = bounds
        center = (low+high)/2
        size = high-low
        cam.data.ortho_scale = max(size.z,math.hypot(size.x,size.y))*1.09
        for name,angle in angles:
            vec = Vector((math.sin(angle),-math.cos(angle),0))
            cam.location = center+vec*max(2,cam.data.ortho_scale*2)
            cam.rotation_euler = vec.to_track_quat("Z","Y").to_euler()
            scene.render.filepath = str((p.out/(prefix+name+".png")).resolve())
            bpy.ops.render.render(write_still=True)
    axes = [("front",0),("quarter",math.pi/4),("side",math.pi/2),("back",math.pi)]
    bounds = [Vector([f(c) for c in zip(*(b[i] for b in boxes.values()))])
              for i,f in enumerate([min,max])]
    shoot("",bounds,axes)
    focus = p.focus or ("Head" if "Head" in boxes else None)
    if focus:
        shoot("detail-",boxes[focus],axes[:3])


def main():
    p = options()
    if not bpy.app.background:
        raise RuntimeError("Use a separate background process")
    if p.out.exists() and any(p.out.iterdir()):
        raise FileExistsError("Choose a fresh output folder")
    p.out.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if p.source:
        if "FINISHED" not in bpy.ops.import_scene.gltf(filepath=str(p.source.resolve())):
            raise ValueError(p.source)
    else:
        body(p)
        face(p)
        dress(p)
        for obj in scene.objects:
            for v in obj.data.vertices:
                v.co *= p.height
            for mod in obj.modifiers:
                mod.thickness *= p.height
            obj.data.update()
    if p.frames:
        root = p.out
        for frame in dict.fromkeys(p.frames):
            p.out = root / f"frame_{frame:04d}"
            p.out.mkdir()
            scene.frame_set(frame)
            bpy.context.view_layer.update()
            boxes = inspect(scene,p)
            if p.views:
                original = set(scene.objects)
                previous_camera = scene.camera
                views(scene,p,boxes)
                scene.camera = previous_camera
                for obj in set(scene.objects)-original:
                    bpy.data.objects.remove(obj,do_unlink=True)
        return
    if p.frame is not None:
        scene.frame_set(p.frame)
    bpy.context.view_layer.update()
    boxes = inspect(scene,p)
    if not p.source:
        bpy.ops.wm.save_as_mainfile(filepath=str((p.out/"study.blend").resolve()))
        result = bpy.ops.export_scene.gltf(filepath=str((p.out/"study.glb").resolve()),export_format="GLB",export_apply=True)
        if "FINISHED" not in result:
            raise RuntimeError(result)
    if p.views:
        views(scene,p,boxes)


if __name__ == "__main__":
    main()
