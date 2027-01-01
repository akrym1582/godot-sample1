"""Save and render the isolated game-bodice fitting comparison."""
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix,Vector
from mathutils.bvhtree import BVHTree
import numpy as np


def item(name,data,collection):
    result=bpy.data.objects.new(name,data)
    collection.objects.link(result)
    return result


def light(scene,name,xyz,energy,size,target):
    settings=bpy.data.lights.new(name,type="AREA")
    settings.energy=energy
    settings.shape="DISK"
    settings.size=size
    ob=item(name,settings,scene.collection)
    ob.location=xyz
    ob.rotation_euler=(target-ob.location).to_track_quat("-Z","Y").to_euler()


def bvh(x,f):
    return BVHTree.FromPolygons(np.asarray(x).tolist(),np.asarray(f).tolist(),all_triangles=True)


def main():
    out=Path(sys.argv[sys.argv.index("--")+1])
    rig=bpy.data.objects["Traveler • Game Rig 91"]
    scene=bpy.context.scene
    near=bpy.data.collections["02 | Near game surfaces"]
    silk=next(ob for ob in near.objects if ob.get("game_part")=="Silk")
    layer=bpy.data.collections.new("07 | Sleeve fitting only")
    scene.collection.children.link(layer)
    retained=silk.copy()
    retained.data=silk.data.copy()
    retained.name="D bodice / collar / hakama"
    layer.objects.link(retained)
    bm=bmesh.new()
    bm.from_mesh(retained.data)
    bm.faces.ensure_lookup_table()
    mask=np.load(out/"retain-silk.npy")
    if len(mask)!=len(bm.faces):
        raise ValueError("Preview face mask does not match the original game mesh.")
    bmesh.ops.delete(bm,geom=[f for f in bm.faces if not mask[f.index]],context="FACES_ONLY")
    bm.to_mesh(retained.data)
    bm.free()
    cloth=bpy.data.materials.new("Woven ivory test sleeve")
    cloth.diffuse_color=(.77,.74,.68,1.)
    cloth.use_nodes=True
    base=cloth.node_tree.nodes.get("Principled BSDF")
    base.inputs["Base Color"].default_value=cloth.diffuse_color
    base.inputs["Roughness"].default_value=.75
    fits=np.load(out/"game-fits.npz")
    poses=np.load(out/"poses.npz")
    objects={}
    for pose in ("stand","bend"):
        skin=bvh(poses[f"form_{pose}"],poses["form_faces"])
        retained_data=poses["Silk_faces"][mask]
        obstacle=bvh(poses[f"Silk_{pose}"],retained_data)
        objects[pose]=[]
        for side in ("Left","Right"):
            mesh=bpy.data.meshes.new(f"{pose} {side} • sewn elbow reserve")
            coords=fits[f"{pose}_{side}_xyz"]
            quads=fits[f"{side}_faces"]
            mesh.from_pydata(coords.tolist(),[],quads.tolist())
            mesh.calc_loop_triangles()
            correction=bmesh.new()
            correction.from_mesh(mesh)
            bmesh.ops.recalc_face_normals(correction,faces=list(correction.faces))
            correction.to_mesh(mesh)
            correction.free()
            uv=mesh.uv_layers.new(name="Material metres")
            flat=fits[f"{side}_material"]*.001
            flat_index=fits[f"{side}_bind"]
            for polygon, face in zip(mesh.polygons,fits[f"{side}_face_ids"]):
                lookup={flat_index[idx]:flat[idx] for idx in face}
                for k in polygon.loop_indices:
                    uv.data[k].uv=lookup[mesh.loops[k].vertex_index]
                polygon.use_smooth=True
            mesh.materials.append(cloth)
            obj=item(mesh.name,mesh,layer)
            lining=obj.modifiers.new("Lining • 0.94 mm",type="SOLIDIFY")
            lining.thickness=.00094
            obj.hide_render=pose!="stand"
            obj.hide_viewport=pose!="stand"
            objects[pose].append(obj)
            mesh.calc_loop_triangles()
            tissue=bvh(coords,[t.vertices[:] for t in mesh.loop_triangles])
            skin_count=len({i for i,_ in tissue.overlap(skin)})
            cloth_count=len({i for i,_ in tissue.overlap(obstacle)})
            print(pose,side,"skin shell intersecting triangles",skin_count,
                  "existing costume intersecting triangles",cloth_count,
                  "total sleeve triangles",len(mesh.loop_triangles),flush=True)

    target=Vector((0.,0.,1.15))
    camera=item("Fitting camera",bpy.data.cameras.new("Orthographic"),scene.collection)
    camera.data.type="ORTHO"
    camera.data.ortho_scale=1.46
    scene.camera=camera
    scene.world=bpy.data.worlds.new("Blue-grey comparison")
    scene.world.use_nodes=True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.10,.16,.22,1.)
    light(scene,"Key",(-2,-4,4.4),290,3.5,target)
    light(scene,"Fill",(3,-2,2.7),160,3.,target)
    light(scene,"Rim",(1,3,2.7),130,2.5,target)
    scene.render.engine="CYCLES"
    scene.cycles.samples=12
    scene.cycles.use_denoising=False
    scene.render.resolution_x=510
    scene.render.resolution_y=490
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="JPEG"
    scene.render.image_settings.quality=94
    bpy.context.preferences.filepaths.save_version=0
    for pose in ("stand","bend"):
        for i,name in enumerate(poses["names"]):
            if name in ("LeftLowerArm","RightLowerArm"):
                rig.pose.bones[name].matrix=Matrix(poses[f"bone_{pose}"][i].tolist())
        for variant in ("original","sleeve"):
            silk.hide_render=variant=="sleeve"
            retained.hide_render=variant!="sleeve"
            for tag,pieces in objects.items():
                for ob in pieces:
                    ob.hide_viewport = ob.hide_render = variant!="sleeve" or pose!=tag
            for view,position in (("front",(0,-3,0)),("rear",(0,3,0)),("side",(-3,0,0))):
                if pose=="bend" and view=="rear":
                    continue
                camera.location=target+Vector(position)
                camera.rotation_euler=(target-camera.location).to_track_quat("-Z","Y").to_euler()
                if pose=="stand" and variant=="sleeve" and view=="front":
                    silk.hide_viewport=True
                    bpy.ops.wm.save_as_mainfile(filepath=str(out/"Traveler-Game-Sleeve-Fit.blend"),compress=True)
                    silk.hide_viewport=False
                scene.render.filepath=str(out/f"{pose}-{variant}-{view}.jpg")
                bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
