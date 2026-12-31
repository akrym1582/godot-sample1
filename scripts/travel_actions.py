"""Build the editable, in-place TravelFar action library with Blender 4.3.
Run in a fresh --factory-startup session. --export-only reads the open .blend.
"""

from math import pi, sin
from pathlib import Path

import sys

import bpy
from mathutils import Euler

ROOT = Path(__file__).resolve().parents[1]
SCENE = bpy.context.scene
FPS = 60
# Local joint rotations in radians. Strike, loading, passing, lift,
# opposite strike, release, recovery and reach. Each row gives upper
# arm, elbow, wrist, thigh, knee and foot pitch. +Z is forward in Godot.
GAITS = {
    "Walk": [
        (.454,-.19,.064,-.42,.15,.18), (.308,-.23,.083,-.30,.24,.052),
        (.091,-.325,.036,-.099,.20,-.13), (-.174,-.44,-.031,.10,.13,-.18),
        (-.263,-.408,-.089,.275,.18,-.33), (-.117,-.33,-.105,-.036,.79,-.37),
        (.16,-.253,-.046,-.415,.76,-.27), (.414,-.176,.027,-.49,.32,.03)],
    "Run": [
        (.58,-.55,.065,-.49,.38,.05), (.21,-.83,.078,-.20,.57,-.32),
        (-.08,-.99,.02,.33,.35,-.42), (-.285,-.95,-.017,.22,1.08,-.62),
        (-.17,-.88,-.084,-.23,1.60,-.58), (.17,-.73,-.066,-.61,1.29,-.33),
        (.56,-.56,-.044,-.79,.92,.02), (.778,-.46,.012,-.67,.45,.13)],
    "Dash": [
        (.55,-.81,.081,-.55,.32,.17), (.125,-1.04,.064,-.019,.48,-.45),
        (-.426,-1.34,.035,.333,.59,-.25), (-.52,-1.246,-.047,.074,1.54,-.64),
        (-.28,-1.14,-.079,-.50,1.92,-.63), (.23,-.91,-.093,-.91,1.49,-.18),
        (.625,-.77,-.034,-.99,.99,.09), (.732,-.62,.049,-.74,.52,.14)]
}
# Frontal weight transfer, compression in millimetres, pelvis yaw,
# spine yaw and forward lean. Opposite support reverses the first and yaw channels.
LOAD = {
    "Walk": [(0,56,-.078,.19,.068),(17,47,.007,.014,.089),
             (23,18,.077,-.183,.062),(16,24,-.004,-.042,.045)],
    "Run": [(0,61,-.074,.184,.156),(18,67,.036,-.013,.209),
            (21,39,.095,-.195,.165),(12,22,.053,-.129,.121)],
    "Dash": [(-2,66,-.060,.154,.314),(12,62,.024,-.043,.352),
             (18,29,.090,-.208,.294),(14,37,.102,-.249,.276)]
}
# Seconds follow the controller's 7 m/s impulse and 19 m/s^2 gravity.
# Per key: pelvis sink, torso pitch, arms L/R, elbows L/R, abduction,
# lead thigh/knee, trailing thigh/knee, ankle extension.
AIR = {
    "Launch": [(0,.065,-.11,-.11,-.11,-.11,.01,-.05,.1,-.05,.1,.0),
               (.065,.201,-.09,-.47,-.5,-.55,.106,-.36,.61,.06,.30,.19),
               (.014,.155,.21,-.72,-.69,-.95,.20,-.81,.92,.17,.52,.32)],
    "Rise": [(.014,.155,.21,-.72,-.69,-.95,.20,-.81,.92,.17,.52,.32),
             (.008,.11,.51,-.82,-.49,-.94,.26,-1.06,1.11,.091,.92,.453),
             (.01,.088,.36,-.53,-.45,-.77,.41,-.91,1.05,.032,1.08,.37)],
    "Fall": [(.01,.088,.36,-.53,-.45,-.77,.41,-.91,1.05,.032,1.08,.37),
             (.013,.106,.11,-.32,-.32,-.55,.49,-.57,.65,.148,.66,.21),
             (.032,.17,.18,.08,-.22,-.34,.262,-.24,.32,.05,.22,.07)],
    "Land": [(.032,.17,.18,.08,-.22,-.34,.262,-.24,.32,.05,.22,.07),
             (.133,.279,.09,.049,-.28,-.33,.17,-.58,1.094,-.53,1.08,.0),
             (.079,.206,-.17,-.146,-.32,-.38,.113,-.47,.88,-.44,.86,.0),
             (.018,.116,-.15,-.12,-.218,-.24,.04,-.204,.38,-.19,.35,.0),
             (0,.065,-.11,-.11,-.11,-.11,.01,-.05,.1,-.05,.1,.0)]
}

def rotation(x, y=0, z=0):
    return Euler((x, y, z), 'ZXY').to_quaternion()


def key(armature, frame, offset, pelvis, spine, limbs, look):
    rotations = {"Pelvis": pelvis, "Spine": spine, "Head": (pelvis @ spine).inverted() @ look}
    for side, values in zip(("L", "R"), limbs):
        for bone, q in zip(("Arm","Elbow","Hand","Thigh","Knee","Foot"), values):
            rotations[bone + side] = q
    for name, q in rotations.items():
        p = armature.pose.bones[name]
        p.rotation_quaternion = q
        p.keyframe_insert("rotation_quaternion", frame=frame, group=name)
    root = armature.pose.bones["Pelvis"]
    root.location = offset
    root.keyframe_insert("location", frame=frame, group="Pelvis")


def author(rig):
    rig.animation_data_create()

    def start(name):
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        rig.animation_data.action = action

    start("Resting")
    for i in range(9):
        b = sin(i*pi/4)
        arms = [(rotation(-.018-.010*b,0,s*(.01+.013*b)),rotation(-.11),rotation(.022*s),
                 rotation(-.05),rotation(.1),rotation(-.05)) for s in (1,-1)]
        key(rig,i*21,(.003*b,.002*b,0),rotation(0),rotation(.018+.01*b),
            arms,rotation(.021+.009*b,.016*sin(i*pi/2)))
    for name, keys in GAITS.items():
        start(name)
        for i in range(9):
            side = 1 if i%8<4 else -1
            x,y,h,c,lean = LOAD[name][i%4]
            arms = []
            for s in (1,-1):
                a,e,w,t,k,f = keys[(i+(0 if s==1 else 4))%8]
                if name == "Walk" and s == 1 and a < 0:
                    e -= .026  # Sword-side hand clears the hilt on the return.
                spread = .06 if name=="Walk" else .098
                arms.append((rotation(a*(1-.016*s),-s*.075*(1-a),s*spread),
                             rotation(e,0,s*.012), rotation(w,s*.06,-s*.035),
                             rotation(t),rotation(k),rotation(f)))
            key(rig,i*({"Walk":5,"Run":4,"Dash":3}[name]),(side*x*.001,-y*.001,0),
                rotation(0,h*side,-side*x*.001),rotation(lean,c*side,side*x*.0026),
                arms,rotation(.022+.06*lean,.009*side*x*.04))
        # Match the incoming and outgoing Bézier slopes, including across
        # the loop boundary. Automatic end handles cause a hitch every stride.
        for curve in rig.animation_data.action.fcurves:
            points = curve.keyframe_points
            for j, point in enumerate(points):
                tangent = (points[(j+1)%8].co.y - points[(j-1)%8].co.y)/6
                width = (points[1].co.x-points[0].co.x)/3
                x, y = point.co
                point.handle_left_type = point.handle_right_type = 'FREE'
                point.handle_left = x-width, y-tangent
                point.handle_right = x+width, y+tangent
    for name, keys in AIR.items():
        start(name)
        for i,(down,lean,l,r,el,er,spread,tl,kl,tr,kr,toe) in enumerate(keys):
            limbs = [(rotation(a,0,s*spread),rotation(e),rotation(-.04*s),
                      rotation(t),rotation(k),rotation(toe-t-k))
                     for a,e,s,t,k in [(l,el,1,tl,kl),(r,er,-1,tr,kr)]]
            key(rig,i*{"Launch":3,"Rise":8,"Fall":11,"Land":4}[name],
                (0,-down,0),rotation(0),rotation(lean),limbs,rotation(.038+.2*lean))
    rig.animation_data.action = bpy.data.actions['Walk']
    SCENE.frame_start, SCENE.frame_end = 0,40
    SCENE.frame_set(0)
    SCENE.render.fps = FPS
    bpy.context.view_layer.objects.active = rig
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'build/IslandLife-Actions.blend'),compress=True)


def export(rig):
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(ROOT/'avatar/Actions.glb'), use_selection=True,
                              export_format='GLB', export_animations=True,
                              export_animation_mode='ACTIONS', export_force_sampling=True,
                              export_frame_range=False, export_current_frame=False,
                              export_optimize_animation_size=True)


if '--export-only' not in sys.argv:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    SCENE = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=str(ROOT/'avatar/TravelFar.glb'), bone_heuristic='BLENDER')
    (ROOT/'build').mkdir(exist_ok=True)
    (ROOT/"build/.gdignore").touch()
    author(next(o for o in SCENE.objects if o.type=='ARMATURE'))
export(next(o for o in SCENE.objects if o.type=='ARMATURE'))
