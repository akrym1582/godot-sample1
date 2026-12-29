"""Run in a fresh background Blender process only."""
import argparse
from contextlib import contextmanager
import json
import math
from pathlib import Path
import sys

import bpy
import numpy as np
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

FRONT = {"-Y": 0, "+X": math.pi / 2, "+Y": math.pi, "-X": -math.pi / 2}


def options():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--source",type=Path,help="Existing .blend, GLB or glTF")
    parser.add_argument("--outfit",choices=["base","yukata","hakama","haori"],default="yukata")
    parser.add_argument("--transparent", action="store_true")
    parser.add_argument("--clay", action="store_true")
    parser.add_argument("--frames", type=int, nargs="+")
    images = parser.add_mutually_exclusive_group()
    images.add_argument("--three-views", action="store_true", help="Only front, side, back and their sheet")
    images.add_argument("--views", action="store_true", help="Three views first, then quarter and details")
    parser.add_argument("--front-axis", choices=FRONT, default="-Y", help="Facing direction in Blender world space")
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
    if (p.transparent or p.clay) and not (p.views or p.three_views):
        parser.error("Use --views or --three-views with --transparent or --clay")
    return p


def visible_meshes(collection):
    if collection.hide_render:
        return
    for obj in collection.objects:
        if obj.type == "MESH" and obj.visible_get() and not obj.hide_render:
            yield obj
    for child in collection.children:
        yield from visible_meshes(child)


def inspect(scene,p):
    deps = bpy.context.evaluated_depsgraph_get()
    boxes, stats, trees = {}, {}, {}
    targets = set(",".join(p.pair).split(","))
    for obj in dict.fromkeys(visible_meshes(scene.collection)):
        evaluated = obj.evaluated_get(deps)
        data = evaluated.data
        verts = [evaluated.matrix_world @ v.co for v in data.vertices]
        if not verts or not data.polygons or not all(math.isfinite(x) for v in verts for x in v):
            raise ValueError(obj.name)
        boxes[obj.name] = [Vector([f(c) for c in zip(*verts)]) for f in (min,max)]
        stats[obj.name] = dict(bounds=[list(v) for v in boxes[obj.name]],
                               triangles=sum(len(poly.vertices)-2 for poly in data.polygons),
                               tiny_faces=sum(poly.area<1e-12 for poly in data.polygons))
        stats[obj.name]["topology"] = topology(data)
        measure_head = obj.name == "Head" and p.front_axis == "-Y"
        if obj.name in targets or measure_head:
            trees[obj.name] = BVHTree.FromPolygons(verts,[list(poly.vertices) for poly in data.polygons])
        if measure_head:
            stats[obj.name]["midline_depth"] = profile(trees[obj.name], boxes[obj.name])
    if not boxes:
        raise ValueError("No visible geometry")
    pairs = {}
    for pair in p.pair:
        a,b = pair.split(",")
        if a not in trees or b not in trees:
            raise ValueError(f"Pair requires two visible meshes at frame {scene.frame_current}: {pair}")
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


@contextmanager
def studio(source, boxes):
    """Isolate one evaluated pose from the source cameras, lights, stage and compositor."""
    deps = bpy.context.evaluated_depsgraph_get()
    scene = bpy.data.scenes.new("Study")
    try:
        for name in boxes:
            obj = source.objects[name].evaluated_get(deps)
            mesh = bpy.data.meshes.new_from_object(obj, depsgraph=deps)
            copy = bpy.data.objects.new(name, mesh)
            copy.matrix_world = obj.matrix_world
            for slot, original in zip(copy.material_slots, obj.material_slots):
                slot.material = original.material
            scene.collection.objects.link(copy)
        yield scene
    finally:
        temporary = [obj.data for obj in scene.objects]
        temporary.extend([scene.world, scene.view_layers[0].material_override])
        for obj in list(scene.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.scenes.remove(scene)
        bpy.data.batch_remove([data for data in temporary if data and not data.users])


def three_view_sheet(folder, names):
    """Keep each panel at its rendered scale, including empty margins and alpha."""
    panels = []
    for name in names:
        image = bpy.data.images.load(str(folder / (name + ".png")), check_existing=False)
        try:
            width, height = image.size
            rgba = np.empty((height, width, 4), dtype=np.float32)
            image.pixels.foreach_get(rgba.ravel())
            panels.append(rgba)
        finally:
            bpy.data.images.remove(image)
    pixels = np.concatenate(panels, axis=1)
    sheet = bpy.data.images.new("Three views", pixels.shape[1], pixels.shape[0], alpha=True)
    try:
        sheet.pixels.foreach_set(pixels.ravel())
        sheet.filepath_raw = str(folder / "three_views.png")
        sheet.file_format = "PNG"
        sheet.save()
    finally:
        bpy.data.images.remove(sheet)


def views(scene,p,boxes):
    scene.render.engine = "CYCLES"
    scene.render.film_transparent = p.transparent
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    if p.clay:
        clay = bpy.data.materials.new("Inspection Clay")
        clay.diffuse_color = (.58,.56,.52,1)
        scene.view_layers[0].material_override = clay
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.render.resolution_x = scene.render.resolution_y = 512
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (.32,.34,.38)
    for direction,power in [((3,-5,5),2.4),((-3,2,3),1.7)]:
        light = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
        scene.collection.objects.link(light)
        light.data.energy = power
        light.data.angle = .3
        light.rotation_euler = Vector(direction).to_track_quat("Z","Y").to_euler()
    cam = bpy.data.objects.new("Review", bpy.data.cameras.new("Review"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = "ORTHO"
    def shoot(prefix,bounds,angles):
        low,high = bounds
        center = (low+high)/2
        size = high-low
        cam.data.ortho_scale = max(size.z,math.hypot(size.x,size.y))*1.09
        cam.data.clip_end = max(100, cam.data.ortho_scale * 4)
        for name,angle in angles:
            angle += FRONT[p.front_axis]
            vec = Vector((math.sin(angle),-math.cos(angle),0))
            cam.location = center+vec*max(2,cam.data.ortho_scale*2)
            cam.rotation_euler = vec.to_track_quat("Z","Y").to_euler()
            scene.render.filepath = str((p.out/(prefix+name+".png")).resolve())
            bpy.ops.render.render(scene=scene.name, write_still=True)
    front, side, back = ("front",0), ("side",math.pi/2), ("back",math.pi)
    quarter = ("quarter",math.pi/4)
    bounds = [Vector([f(c) for c in zip(*(b[i] for b in boxes.values()))])
              for i,f in enumerate([min,max])]
    shoot("",bounds,[front,side,back])
    three_view_sheet(p.out, [front[0],side[0],back[0]])
    if p.three_views:
        return
    shoot("",bounds,[quarter])
    focus = p.focus or ("Head" if "Head" in boxes else None)
    if focus:
        shoot("detail-",boxes[focus],[front,quarter,side])


def main():
    p = options()
    if not bpy.app.background:
        raise RuntimeError("Use a separate background process")
    if p.out.exists() and any(p.out.iterdir()):
        raise FileExistsError("Choose a fresh output folder")
    p.out = p.out.resolve()
    p.out.mkdir(parents=True,exist_ok=True)
    native = p.source and p.source.suffix.lower() == ".blend"
    if native:
        bpy.ops.wm.open_mainfile(filepath=str(p.source.resolve()), load_ui=False, use_scripts=False)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if p.source and not native:
        if "FINISHED" not in bpy.ops.import_scene.gltf(filepath=str(p.source.resolve())):
            raise ValueError(p.source)
    elif not p.source:
        body(p)
        face(p)
        dress(p)
        for obj in scene.objects:
            for v in obj.data.vertices:
                v.co *= p.height
            for mod in obj.modifiers:
                mod.thickness *= p.height
            obj.data.update()
    root = p.out
    for frame in dict.fromkeys(p.frames or [p.frame]):
        if p.frames:
            p.out = root / f"frame_{frame:04d}"
            p.out.mkdir()
        if frame is not None:
            scene.frame_set(frame)
        bpy.context.view_layer.update()
        boxes = inspect(scene,p)
        if not p.source:
            bpy.ops.wm.save_as_mainfile(filepath=str(p.out / "study.blend"))
            result = bpy.ops.export_scene.gltf(filepath=str(p.out / "study.glb"), export_format="GLB", export_apply=True)
            if "FINISHED" not in result:
                raise RuntimeError(result)
        if p.views or p.three_views:
            with studio(scene, boxes) as photo:
                views(photo,p,boxes)


if __name__ == "__main__":
    main()
