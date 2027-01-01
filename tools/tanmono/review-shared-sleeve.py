"""Preserve the master armature/materials while reviewing a welded fit."""
from pathlib import Path
import sys

import bpy
from mathutils import Matrix,Vector
import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parent))
from importlib import import_module
review=import_module("review-game-sleeve")


def snapshots(obj,rig,source,poses,fit):
    base=np.asarray([v.co[:] for v in obj.data.vertices])
    obj.shape_key_add(name="Basis")
    inverse=np.array([np.array(rig.data.bones[group.name].matrix_local.inverted()) for group in obj.vertex_groups])
    weights=np.zeros((len(base),len(inverse)),dtype=np.float32)
    for vertex in obj.data.vertices:
        for group in vertex.groups:
            weights[vertex.index,group.group]=group.weight
    keys={}
    for pose,frame in (("stand",1),("bend",30)):
        mapped={name:i for i,name in enumerate(poses["names"])}
        matrices=np.array([poses["bone_"+pose][mapped[group.name]] for group in obj.vertex_groups])
        transforms = matrices @ inverse
        active=np.flatnonzero(np.linalg.norm(fit[pose]-poses["Silk_"+pose],axis=1)>1.e-7)
        placement=base.copy()
        blended=np.einsum("vn,nij->vij",weights[active],transforms[:,:3,:3])
        correction=(fit[pose]-poses["Silk_"+pose])[active]
        placement[active]+=np.linalg.solve(blended,correction[:,:,None])[:,:,0]
        key=obj.shape_key_add(name=pose+" • stitched sleeve shape")
        key.data.foreach_set("co",placement.astype(np.float32).ravel())
        keys[pose]=key
    return keys


def main():
    workspace, fit_path=map(Path,sys.argv[sys.argv.index("--")+1:][:2])
    poses=np.load(workspace/"poses.npz")
    fit=np.load(fit_path/"weld-fit.npz")
    rig=bpy.data.objects["Traveler • Game Rig 91"]
    scene=bpy.context.scene
    near=bpy.data.collections["02 | Near game surfaces"]
    source=next(obj for obj in near.objects if obj.get("game_part")=="Silk")
    layer=bpy.data.collections.new("07 | Shared sleeve seam comparison")
    scene.collection.children.link(layer)
    variant=source.copy()
    variant.data=source.data.copy()
    variant.name="Silk • shared sleeve join"
    layer.objects.link(variant)
    keys=snapshots(variant,rig,source,poses,fit)
    target=Vector((0.,0.,1.15))
    camera=review.item("Fitting camera",bpy.data.cameras.new("Orthographic"),scene.collection)
    camera.data.type="ORTHO"
    camera.data.ortho_scale=1.46
    scene.camera=camera
    scene.world=bpy.data.worlds.new("Blue-grey comparison")
    scene.world.use_nodes=True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.10,.16,.22,1.)
    review.light(scene,"Key",(-2,-4,4.4),290,3.5,target)
    review.light(scene,"Fill",(3,-2,2.7),160,3.,target)
    review.light(scene,"Rim",(1,3,2.7),130,2.5,target)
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
        source.hide_render=True
        variant.hide_render=False
        for label,key in keys.items():
            key.value=float(label==pose)
        bpy.context.view_layer.update()
        evaluated=variant.evaluated_get(bpy.context.evaluated_depsgraph_get())
        actual=np.asarray([v.co[:] for v in evaluated.data.vertices])
        error=float(np.max(abs(actual-fit[pose])))
        if error>0.00003:
            raise ValueError(f"Posed sleeve residual {error} m")
        print("POSE",pose, "shared sleeve shape recovered in Blender",error,"m",flush=True)
        for view,position in (("front",(0,-3,0)),("rear",(0,3,0)),("side",(-3,0,0))):
            camera.location=target+Vector(position)
            camera.rotation_euler=(target-camera.location).to_track_quat("-Z","Y").to_euler()
            if view=="front" and pose=="stand":
                source.hide_viewport=True
                bpy.ops.wm.save_as_mainfile(filepath=str(fit_path/"Traveler-Shared-Sleeve-Seam.blend"),compress=True)
                source.hide_viewport=False
            scene.render.filepath=str(fit_path/f"{pose}-shared-{view}.jpg")
            bpy.ops.render.render(write_still=True)


if __name__=="__main__":
    main()
