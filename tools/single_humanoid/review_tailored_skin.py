"""Render the unchanged Blender skin at the camera of the Tailored D diagnostic."""
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

FOCUS = Vector((0., 0., 1.12))
DISTANCE = 2.65
ANGLES = (0., .60, math.pi/2, math.pi)


def use_diagnostic_lights(scene):
    scene.world = bpy.data.worlds.new("Matched diffuse context")
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes["Background"]
    background.inputs[0].default_value = (.13,.20,.28,1.)
    background.inputs[1].default_value = .65
    for name, direction, energy in (
        ("Key",(-1.,-1.1,1.5),2.),
        ("Sky",(.8,.2,1.8),.7),
    ):
        light = bpy.data.lights.new(name,"SUN")
        light.energy = energy
        light.angle = .27
        source = bpy.data.objects.new(name,light)
        scene.collection.objects.link(source)
        source.rotation_euler = (-Vector(direction)).to_track_quat("-Z","Y").to_euler()


def bend(rig):
    for side in ("Left","Right"):
        upper, lower, hand = [rig.pose.bones[side+tag] for tag in ("UpperArm","LowerArm","Hand")]
        axis = (lower.head-upper.head).normalized()
        current = (hand.head-lower.head).normalized()
        facing = Vector((0.,-1.,0.))
        forward = (facing-axis*facing.dot(axis)).normalized()
        pivot = Matrix.Translation(lower.head)
        lower.matrix = pivot @ current.rotation_difference(forward).to_matrix().to_4x4() @ pivot.inverted() @ lower.matrix


def main():
    output = Path(sys.argv[sys.argv.index("--")+1])
    scene = bpy.context.scene
    rig = bpy.data.objects["Traveler • Game Rig 91"]
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    camera = bpy.data.objects.new("Matched camera",bpy.data.cameras.new("Perspective"))
    scene.collection.objects.link(camera)
    # Godot's default KEEP_HEIGHT makes its FOV vertical.
    camera.data.sensor_fit = "VERTICAL"
    camera.data.angle_y = math.radians(36.)
    scene.camera = camera
    use_diagnostic_lights(scene)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 18
    scene.cycles.use_denoising = False
    scene.render.resolution_x,scene.render.resolution_y = 768,432
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "JPEG"
    scene.view_settings.view_transform = "Standard"
    for angle, label in [(a,str(i)) for i,a in enumerate(ANGLES)]+[(math.pi/2,"bend")]:
        if label=="bend":
            bend(rig)
            bpy.context.view_layer.update()
        camera.location = FOCUS+Vector((DISTANCE*math.sin(angle),-DISTANCE*math.cos(angle),.045))
        camera.rotation_euler = (FOCUS-camera.location).to_track_quat("-Z","Y").to_euler()
        scene.render.filepath = str(output/f"blender-{label}.jpg")
        bpy.ops.render.render(write_still=True)


if __name__=="__main__":
    main()
