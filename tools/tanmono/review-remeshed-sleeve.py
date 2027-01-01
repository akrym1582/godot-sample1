"""Build and render the welded Blender fitting study without changing master assets."""
import json
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from importlib import import_module

review = import_module("review-game-sleeve")
SIDES = ("Left", "Right")


def cloth_material():
    cloth = bpy.data.materials.new("Ivory woven sleeve • fitting")
    cloth.diffuse_color = (.77, .74, .68, 1.)
    cloth.use_nodes = True
    base = cloth.node_tree.nodes.get("Principled BSDF")
    base.inputs["Base Color"].default_value = cloth.diffuse_color
    base.inputs["Roughness"].default_value = .75
    return cloth


def patch(name, points, faces, collection, cloth, panel_uv=None, thickness=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(np.asarray(points).tolist(), [], np.asarray(faces).tolist())
    mesh.materials.append(cloth)
    if panel_uv:
        coords = mesh.uv_layers.new(name="Flat cloth metres")
        for poly in mesh.polygons:
            values = panel_uv.get(poly.index)
            if values is not None:
                for loop, value in zip(poly.loop_indices, values):
                    coords.data[loop].uv = value
    for p in mesh.polygons:
        p.use_smooth = True
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj = review.item(name, mesh, collection)
    if thickness:
        lining = obj.modifiers.new("Lining • 0.94 mm", type="SOLIDIFY")
        lining.thickness = .00094
    return obj


def delete_faces(obj, keep):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[p for p in bm.faces if not keep[p.index]], context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def main():
    stage = Path(sys.argv[sys.argv.index("--")+1])
    scene = bpy.context.scene
    rig = bpy.data.objects["Traveler • Game Rig 91"]
    standard = bpy.data.collections["02 | Near game surfaces"]
    silk = next(o for o in standard.objects if o.get("game_part") == "Silk")
    layer = bpy.data.collections.new("07 | Welded sleeve fitting study")
    scene.collection.children.link(layer)
    draft = bpy.data.collections.new("08 | Cut panels and sewing-line dimensions")
    scene.collection.children.link(draft)
    draft.hide_viewport = draft.hide_render = True
    cloth = cloth_material()
    poses = np.load(stage/"poses.npz")
    old = np.load(stage/"game-fits.npz")
    data = np.load(stage/"remeshed-sleeves.npz")
    skip,size = data["kosode_span"]
    spans = json.loads((stage/"spans/Traveler.glb.json").read_text())
    skirt = np.zeros(len(poses["Silk_faces"]),dtype=bool)
    for key,(_,begin,count) in spans.items():
        if key.startswith("Hakama"):
            skirt |= np.all((poses["Silk_faces"]>=begin)&(poses["Silk_faces"]<begin+count),axis=1)
    patched_model = {}
    for variant, keep in (("slim",np.load(stage/"retain-silk.npy")),
                          ("welded",~np.all((poses["Silk_faces"]>=skip)&(poses["Silk_faces"]<skip+size),axis=1))):
        kept = silk.copy()
        kept.data = silk.data.copy()
        kept.name = f"{variant} • existing costume"
        layer.objects.link(kept)
        delete_faces(kept, keep)
        patched_model[variant] = kept

    faces = data["body_faces"].tolist()
    sleeve_face_start = len(faces)
    material = {}
    for side in SIDES:
        uv = data[side+"_uv_m"]
        material.update({i: v for i, v in enumerate(uv, start=len(faces))})
        faces.extend(data[side+"_faces"].tolist())
        flat = data[side+"_draft_mm"] * .001
        layout = np.column_stack((flat + [0 if side=="Left" else .40,-.588], np.zeros(len(flat))))
        panel = patch(f"{side} • flat cut", layout, data[side+"_draft_faces"], draft, cloth, thickness=False)
        panel["units"] = "m"
        panel["sleeve_fold_row"] = 0
        grid = data[side+"_draft_grid"]
        for name, selection in (
            ("Sleeve fold", grid[:,1]==0),
            ("Bodice attachment", (grid[:,0]==0)&(abs(grid[:,1])<=5)),
            ("Wrist opening", (grid[:,0]==8)&(abs(grid[:,1])<=5)),
            ("Furi opening", (grid[:,0]==0)&(abs(grid[:,1])>=5)),
        ):
            panel.vertex_groups.new(name=name).add(np.flatnonzero(selection).tolist(),1.,"REPLACE")
    report = {}
    objects = {}
    for pose in ("stand","bend"):
        kept_xyz = poses[f"Silk_{pose}"]
        all_xyz = np.concatenate([kept_xyz[skip:skip+size//2],
                                  *(data[f"{pose}_{side}_xyz"] for side in SIDES)])
        garment = patch(f"{pose} • shared bodice and sleeves", all_xyz, faces, layer, cloth, material)
        garment["sewn_boundary"] = "Shared vertex/edge IDs between sleeve and body."
        # Render the approved slim stand and bend placements under this
        # exact camera, as well as the original game costume.
        previous = []
        for side in SIDES:
            previous.append(patch(f"{pose} {side} • previous slim", old[f"{pose}_{side}_xyz"],
                                  old[f"{side}_faces"],layer,cloth))
        objects[pose] = {"slim":previous, "welded":[garment]}
        skin = review.bvh(poses[f"form_{pose}"], poses["form_faces"])
        actual = review.bvh(poses[f"Skin_{pose}"], poses["Skin_faces"])
        hakama = review.bvh(kept_xyz, poses["Silk_faces"][skirt])
        tissue = review.bvh(all_xyz, faces[sleeve_face_start:])
        report[pose] = {"sleeve_triangles":len(faces)-sleeve_face_start,
                        "fit_shell_faces":len({i for i,_ in tissue.overlap(skin)}),
                        "visible_skin_mesh_faces":len({i for i,_ in tissue.overlap(actual)}),
                        "hakama_faces":len({i for i,_ in tissue.overlap(hakama)})}
    (stage/"contact-review.json").write_text(json.dumps(report, indent=2)+"\n")

    target = Vector((0.,0.,1.18))
    camera = review.item("Matched fitting camera", bpy.data.cameras.new("Orthographic"), scene.collection)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 1.46
    scene.camera = camera
    scene.world = bpy.data.worlds.new("Blue-grey comparison")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.10,.16,.22,1.)
    review.light(scene,"Key",(-2,-4,4.4),290,3.5,target)
    review.light(scene,"Fill",(3,-2,2.7),160,3.,target)
    review.light(scene,"Rim",(1,3,2.7),130,2.5,target)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 14
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = 510,490
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "JPEG"
    bpy.context.preferences.filepaths.save_version = 0
    for pose in ("stand","bend"):
        for i,name in enumerate(poses["names"]):
            if name in ("LeftLowerArm","RightLowerArm"):
                rig.pose.bones[name].matrix = Matrix(poses[f"bone_{pose}"][i].tolist())
        for variant in ("original","slim","welded"):
            silk.hide_viewport = silk.hide_render = variant!="original"
            for tag,obj in patched_model.items():
                obj.hide_viewport = obj.hide_render = variant!=tag
            for tag,comparison in objects.items():
                for event,meshes in comparison.items():
                    for ob in meshes:
                        ob.hide_viewport = ob.hide_render = tag!=pose or event!=variant
            for view, position in (("front",(0,-3,0)),("rear",(0,3,0)),("side",(-3,0,0))):
                camera.location = target + Vector(position)
                camera.rotation_euler = (target-camera.location).to_track_quat("-Z","Y").to_euler()
                if (pose,variant,view)==("stand","welded","front"):
                    bpy.ops.wm.save_as_mainfile(filepath=str(stage/"Traveler-Remeshed-Sleeve.blend"),compress=True)
                    if "--save-only" in sys.argv:
                        return
                if "--save-only" in sys.argv:
                    continue
                scene.render.filepath = str(stage/f"{pose}-{variant}-{view}.jpg")
                bpy.ops.render.render(write_still=True)


if __name__=="__main__":
    main()
