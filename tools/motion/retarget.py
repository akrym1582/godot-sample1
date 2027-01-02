"""Offline motion import. Run under Blender 4.3.2 with --disable-autoexec."""

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import sys
from urllib.parse import unquote, urlsplit

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector


HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
SCHEMA = "islandlife.humanoid/1"
SIDES = ("Left", "Right")
PARENTS = {"Spine": "Hips", "Head": "Spine"}
for side in SIDES:
    for chain in (("Spine", "UpperArm", "LowerArm", "Hand"),
                  ("Hips", "UpperLeg", "LowerLeg", "Foot")):
        parent = chain[0]
        for joint in chain[1:]:
            PARENTS[side+joint] = parent
            parent = side+joint
BODY = ("Hips", *PARENTS)
DIRECTION = {parent: child for child, parent in PARENTS.items()
             if child.endswith(("LowerArm", "Hand", "LowerLeg", "Foot"))}
AXES = {"+X": (1, 0, 0), "-X": (-1, 0, 0), "+Y": (0, 1, 0), "-Y": (0, -1, 0)}
UP = Vector((0, 0, 1))


def fail(message):
    raise ValueError(message)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def profile(name):
    builtin = HERE / "profiles" / (name+".json")
    path = builtin if builtin.is_file() else Path(name)
    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("schema") != SCHEMA:
        fail("Expected profile schema "+SCHEMA)
    return data, digest(path)


def normalized(name):
    # Discard namespace prefixes such as mixamorig: and punctuation only.
    return re.sub(r"[^a-z0-9]", "", name.rsplit(":", 1)[-1].lower())


def resolve(rig, entries, target, fingers, forward):
    names = {}
    for bone in rig.data.bones:
        names.setdefault(normalized(bone.name), []).append(bone.name)
    result = {}
    for key in ("Root", *target):
        if key not in BODY and key != "Root" and not fingers:
            continue
        choice = entries.get(key, [])
        if isinstance(choice, str):
            matches = [choice] if choice in rig.data.bones else []
        else:
            matches = sorted({name for alias in choice for name in names.get(normalized(alias), ())})
        if len(matches) > 1:
            fail(f"Ambiguous {key}: {', '.join(matches)}. Supply an exact profile name.")
        if not matches:
            if key in BODY:
                fail(f"Required bone missing: {key}")
            continue
        result[key] = matches[0]
    if len(set(result.values())) != len(result):
        fail("One source bone has multiple semantics.")
    inverse = {name:key for key,name in result.items()}
    for key, name in result.items():
        parent = PARENTS.get(key)
        if key == "Hips" and "Root" in result:
            parent = "Root"
        if key not in BODY and key != "Root":
            side = next(side for side in SIDES if key.startswith(side))
            finger = re.sub(r"(Metacarpal|Proximal|Intermediate|Distal)$","",key)
            chain = [part for part in target if re.sub(
                r"(Metacarpal|Proximal|Intermediate|Distal)$","",part)==finger]
            order = chain.index(key)
            parent = chain[order-1] if order else side+"Hand"
            if parent not in result:
                fail(f"Incomplete finger chain: {key} requires {parent}")
        actual = next((inverse[b.name] for b in rig.data.bones[name].parent_recursive
                       if b.name in inverse),None)
        if actual != parent:
            fail(f"{name} ({key}): expected mapped ancestor {parent}, got {actual}")
    left = UP.cross(Vector(AXES[forward]))
    for joint in ("UpperArm", "UpperLeg"):
        a, b = (rig.matrix_world @ rig.data.bones[result[side+joint]].head_local for side in SIDES)
        if (a-b).dot(left) <= 0.00001:
            fail(f"{joint}: left/right inconsistent with forward {forward}; check mapping and axes")
    return result


def dependencies(path):
    suffix = path.suffix.lower()
    if suffix == ".glb":
        with path.open("rb") as stream:
            header = stream.read(20)
            if len(header) != 20:
                fail("Truncated GLB header.")
            magic, version, total, length, chunk = struct.unpack("<4sIII4s",header)
            if (magic, version, chunk) != (b"glTF",2,b"JSON") or total != path.stat().st_size or length > total-20:
                fail("Invalid GLB JSON chunk.")
            document = json.loads(stream.read(length))
    elif suffix == ".gltf":
        document = json.loads(path.read_text(encoding="utf-8"))
    else:
        return {}
    result = {}
    for entry in document.get("buffers", []) + document.get("images", []):
        uri = entry.get("uri", "")
        if not uri or uri.startswith("data:"):
            continue
        parsed = urlsplit(uri)
        relative = Path(unquote(parsed.path))
        local = (path.parent / relative).resolve()
        if (parsed.scheme or parsed.netloc or parsed.query or parsed.fragment
                or relative.is_absolute() or not local.is_relative_to(path.parent)):
            fail("GLB/glTF sidecars must be relative local files under the source folder.")
        result[uri] = digest(local)
    return result


def load_source(path, args):
    before = set(bpy.data.objects)
    if path.suffix.lower() == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(path), use_image_search=False)
    elif path.suffix.lower() in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=str(path), bone_heuristic="BLENDER")
    elif path.suffix.lower() == ".bvh":
        bpy.ops.import_anim.bvh(filepath=str(path), axis_forward=args.bvh_forward,
                               axis_up=args.bvh_up, update_scene_fps=True)
    else:
        fail("Select a local FBX, GLB/glTF or BVH file.")
    objects = set(bpy.data.objects)-before
    rigs = sorted((obj for obj in objects if obj.type == "ARMATURE"), key=lambda obj: obj.name)
    if args.armature:
        rigs = [obj for obj in rigs if obj.name == args.armature]
    if len(rigs) != 1:
        fail(f"Select one --armature. Candidates: {[obj.name for obj in rigs]}")
    rig = rigs[0]
    data = rig.animation_data
    if not data:
        fail("The selected armature has no animation.")
    actions = {strip.action.name: strip.action for track in data.nla_tracks
               for strip in track.strips if strip.action}
    if data.action:
        actions[data.action.name] = data.action
    if args.inspect:
        print(json.dumps({"armature": rig.name,
                          "bones": {b.name: b.parent.name if b.parent else None for b in rig.data.bones},
                          "actions": {name: list(act.frame_range) for name, act in sorted(actions.items())}},
                         indent=2))
        return None, None, objects
    if args.action not in actions and (args.action or len(actions) != 1):
        fail(f"Select exact --action. Candidates: {sorted(actions)}")
    action = actions[args.action] if args.action else next(iter(actions.values()))
    for track in data.nla_tracks:
        track.mute = True
    rig.animation_data.action = action
    return rig, action, objects


def armature_basis(matrix):
    columns = [matrix.to_3x3().col[i] for i in range(3)]
    lengths = [v.length for v in columns]
    if (min(lengths) < 1e-8 or matrix.to_3x3().determinant() <= 0.0
            or max(lengths)/min(lengths)>1.0001
            or any(abs(columns[i].normalized().dot(columns[j].normalized()))>1e-4
                   for i,j in ((0,1),(0,2),(1,2)))):
        fail("Armature object transform has reflection, shear or nonuniform scale.")
    return matrix.to_quaternion()


def frame_set(scene, frame):
    scene.frame_set(math.floor(frame), subframe=frame-math.floor(frame))


def xy(vector):
    return Vector((vector.x, vector.y, 0))


def palm_basis(points, side):
    """Use knuckle locations, independent of exporter bone roll."""
    wrist = points[side+"Hand"]
    index = points[side+"IndexProximal"]
    little = points[side+"LittleProximal"]
    length = (index+little)*.5-wrist
    width = index-little
    normal = width.cross(length)
    if min(length.length, width.length) < 1e-5 or normal.length < 1e-8:
        fail(f"Degenerate anatomical palm at {side}")
    along = length.normalized()
    normal.normalize()
    across = along.cross(normal).normalized()
    return Matrix((across, along, normal)).transposed().to_quaternion()


def bake(args, profile_data, source, action, source_map, rig, target_map):
    scene = bpy.context.scene
    start, end = (args.crop or action.frame_range)
    lo, hi = action.frame_range
    if start < lo or end > hi or start >= end:
        fail(f"Crop {start, end} is outside a nonzero action range {lo, hi}.")
    src_fps = scene.render.fps / scene.render.fps_base
    count = max(1, round((end-start)*args.fps/src_fps))
    if count > 36000:
        fail("Crop to at most 36000 output intervals per clip.")
    armature_basis(source.matrix_world)
    src_forward = Vector(AXES[args.forward or profile_data["forward"]])
    target_forward = Vector(AXES["-Y"])
    axis = Quaternion(UP, math.atan2(src_forward.cross(target_forward).z,src_forward.dot(target_forward)))
    alignment = args.alignment or profile_data.get("alignment", "rest")
    mapped = {key: name for key,name in target_map.items() if key in source_map}
    # Each side's upper+lower leg lengths represent the unit/proportion scale.
    def height(names, armature):
        def pos(key):
            return armature.matrix_world @ armature.data.bones[names[key]].head_local
        return sum((pos(side+"UpperLeg")-pos(side+"LowerLeg")).length
                   +(pos(side+"LowerLeg")-pos(side+"Foot")).length for side in SIDES)/2
    source_height = height(source_map, source)
    if source_height < 1e-7:
        fail("Degenerate source leg lengths.")
    scale = args.scale if args.scale is not None else height(mapped, rig)/source_height
    rest = {key: axis @ (source.matrix_world @ source.data.bones[name].head_local)
            for key,name in source_map.items()}
    target_rest = {key: rig.data.bones[name].matrix_local.copy() for key,name in mapped.items()}
    orient = armature_basis(source.matrix_world)
    # Pose-space basis correction includes static roll, armature axis and
    # optional geometric swing. It never edits either skeleton's rest.
    correction = {}
    offsets = profile_data.get("rotation_offset_degrees",{})
    if not offsets.keys() <= mapped.keys():
        fail("Rotation offsets must refer to mapped target semantics.")
    palm_alignment = {}
    if profile_data.get("palm_alignment"):
        for side in SIDES:
            required = {side+joint for joint in ("Hand", "IndexProximal", "LittleProximal")}
            if not required <= mapped.keys():
                fail(f"Palm alignment needs the {side} hand and knuckle mappings; enable --fingers.")
            palm_alignment[side] = palm_basis(rest,side) @ palm_basis(
                {key: matrix.translation for key,matrix in target_rest.items()},side).inverted()
    for key, name in mapped.items():
        source_rest = axis @ orient @ source.data.bones[source_map[key]].matrix_local.to_quaternion()
        swing = Quaternion()
        if alignment == "direction" and key in DIRECTION:
            child = DIRECTION[key]
            a = target_rest[child].translation-target_rest[key].translation
            b = rest[child]-rest[key]
            if min(a.length,b.length)<1e-7:
                fail(f"Degenerate direction at {key}")
            swing = a.rotation_difference(b)
        if key.endswith("Hand") or key not in BODY and key != "Root":
            side = "Left" if key.startswith("Left") else "Right"
            if side in palm_alignment:
                swing = palm_alignment[side]
        degrees = offsets.get(key,(0,0,0))
        if len(degrees)!=3 or not all(math.isfinite(x) for x in degrees):
            fail(f"Expected three finite local XYZ degrees for {key}")
        tweak = Euler(tuple(math.radians(x) for x in degrees),"XYZ").to_quaternion()
        correction[key] = source_rest.inverted() @ swing @ target_rest[key].to_quaternion() @ tweak

    # KayKit separates the wrist pivot and the weighted hand. Collapse
    # the two rotations in the forearm frame, while keeping the wrist pivot.
    hand_chain = {}
    if args.kaykit_split_hands:
        for side, suffix in zip(SIDES, ("l", "r")):
            hand = side+"Hand"
            arm = side+"LowerArm"
            wrist = source.pose.bones[source_map[hand]]
            weighted = source.pose.bones.get("hand."+suffix)
            if weighted is None or weighted.parent != wrist or wrist.parent.name != source_map[arm]:
                fail("Expected KayKit forearm, wrist and weighted hand chain at "+side)
            forearm = wrist.parent
            rest_relative = (forearm.bone.matrix_local.to_quaternion().inverted()
                             @ weighted.bone.matrix_local.to_quaternion())
            hand_chain[hand] = (forearm, weighted, rest_relative, correction[arm])
    poses, path, headings, hand_deltas = [], [], [], []
    for i in range(count+1):
        frame_set(scene, start+(end-start)*i/count)
        objq = armature_basis(source.matrix_world)
        hand_deltas.append({})
        for key, (forearm, weighted, rest_relative, frame) in hand_chain.items():
            relative = forearm.matrix.to_quaternion().inverted() @ weighted.matrix.to_quaternion()
            hand_deltas[-1][key] = frame.inverted() @ relative @ rest_relative.inverted() @ frame
        sampled = {key: axis @ objq @ source.pose.bones[name].matrix.to_quaternion()
                   for key,name in source_map.items()}
        poses.append({key: (sampled[key]@correction[key]).normalized() for key in mapped})
        name = source_map["Hips"]
        path.append((axis @ (source.matrix_world @ source.pose.bones[name].head)-rest["Hips"])*scale)
        headings.append(sampled.get("Root"))
    rig.animation_data_create()
    output = bpy.data.actions.new(args.name)
    output.use_fake_user = True
    rig.animation_data.action = output
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"

    removed, samples, previous, first = [], [], {}, {}
    max_length_error = 0.
    previous_heading = 0.
    for i, targets in enumerate(poses):
        drift = xy(path[0].lerp(path[-1],i/count)) if args.planar == "detrend" else xy(path[i])
        heading = 0.
        if headings[i] and args.root_yaw == "extract":
            delta = headings[i] @ headings[0].inverted()
            facing = delta @ Vector((0,-1,0))
            heading = math.atan2(facing.x,-facing.y)
            heading += math.tau*round((previous_heading-heading)/math.tau)
            previous_heading = heading
        inverse_yaw = Quaternion(UP, -heading)
        planar = inverse_yaw @ (path[i]-drift) + UP*args.height_offset
        offset = rig.data.bones[mapped["Hips"]].matrix_local.to_quaternion().inverted() @ planar
        removed.append({"t":i/args.fps,"planar_m":list(drift-xy(path[0])),"yaw_rad":heading})
        rig.pose.bones[mapped["Hips"]].location = offset
        rig.pose.bones[mapped["Hips"]].keyframe_insert("location", frame=i, group="Pelvis")
        # Index order places parents before children. Target mapped joints
        # must be direct descendants of mapped joints so no auxiliary
        # channel needs to be touched.
        world = {}
        for key, name in mapped.items():
            bone = rig.pose.bones[name]
            parent = bone.parent
            parent_world = world[parent.name] if parent else Quaternion()
            rest_local = bone.bone.matrix_local.to_quaternion()
            if parent:
                rest_local = parent.bone.matrix_local.to_quaternion().inverted() @ rest_local
            rotation = (rest_local.inverted() @ parent_world.inverted() @ inverse_yaw @ targets[key]).normalized()
            if key in hand_chain:
                rotation = (rest_local.inverted() @ hand_deltas[i][key] @ rest_local).normalized()
            if key in previous and rotation.dot(previous[key])<0:
                rotation.negate()
            bone.rotation_quaternion = rotation
            bone.keyframe_insert("rotation_quaternion",frame=i,group=name)
            previous[key] = rotation.copy()
            if i == 0:
                first[key] = rotation.copy()
            world[name] = parent_world @ rest_local @ rotation if key in hand_chain else inverse_yaw @ targets[key]
        bpy.context.view_layer.update()
        for name in mapped.values():
            bone = rig.pose.bones[name]
            if bone.parent:
                posed = (bone.head-bone.parent.head).length
                baseline = (bone.bone.head_local-bone.parent.bone.head_local).length
                max_length_error = max(max_length_error,abs(posed-baseline))
        samples.append({key: list(rig.pose.bones[mapped[key]].head)
                        for key in ("Hips","LeftFoot","RightFoot","LeftHand","RightHand")})
    for curve in output.fcurves:
        for key in curve.keyframe_points:
            key.interpolation = "LINEAR"

    # Foot data is a measured ankle proxy, with no IK or contact claim.
    contacts = {}
    for side in SIDES:
        name = side+"Foot"
        points = [Vector(sample[name]) for sample in samples]
        lowest = min(p.z for p in points)
        contact = []
        for i,p in enumerate(points):
            j,k = max(0,i-1),min(count,i+1)
            # In-place locomotion feet move back even while bearing weight.
            # Use vertical speed only; report horizontal travel separately.
            if p.z-lowest <= .045 and abs(points[k].z-points[j].z)*args.fps/(k-j) < .35:
                contact.append(i)
        contacts[side] = {"candidate_frames":contact,"min_ankle_m":lowest,
                          "max_ankle_m":max(p.z for p in points),
                          "seam_m":(points[0]-points[-1]).length,
                          "seam_velocity_difference_mps":((points[1]-points[0])-(points[-1]-points[-2])).length*args.fps,
                          "horizontal_speed_peak_mps":max(xy(a-b).length*args.fps for a,b in zip(points,points[1:]))}
    angular_seam = max(2*math.acos(min(1.,abs(first[k].dot(previous[k]))))
                       for k in mapped)
    return output, {"input_fps":src_fps,"crop_scene_frames":[start,end],"fps":args.fps,
                    "frames":count+1,"duration_s":count/args.fps,"scale":scale,"alignment":alignment,
                    "contacts":contacts,"loop":args.loop,"blend_in_s":args.blend,"blend_out_s":args.blend,
                    "minimum_pelvis_m":min(s["Hips"][2] for s in samples),
                    "maximum_pelvis_m":max(s["Hips"][2] for s in samples),
                    "pelvis_planar_seam_m":xy(Vector(samples[-1]["Hips"])-Vector(samples[0]["Hips"])).length,
                    "local_rotation_seam_rad":angular_seam,
                    "pelvis_planar_excursion_m":max(xy(Vector(s["Hips"])-Vector(samples[0]["Hips"])).length
                                                    for s in samples),"max_joint_length_error_m":max_length_error,
                    "height_offset_m":args.height_offset,
                    "planar":args.planar,"root_yaw":args.root_yaw}, removed


def export_glb(path, rig, mapped):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=str(path), use_selection=True,
                              export_format="GLB", export_animation_mode="ACTIONS",
                              export_animations=True, export_force_sampling=True,
                              export_frame_range=False, export_current_frame=False,
                              export_optimize_animation_size=False)
    raw = path.read_bytes()
    length, tag = struct.unpack_from("<I4s", raw, 12)
    if tag != b"JSON":
        fail("Missing GLB JSON chunk.")
    doc = json.loads(raw[20:20+length])
    if len(doc.get("animations", [])) != 1 or "meshes" in doc:
        fail("Expected one animation and no meshes.")
    clip = doc["animations"][0]
    channels = []
    samplers = []
    for channel in clip["channels"]:
        target = channel["target"]
        name = doc["nodes"][target["node"]]["name"]
        if ((target["path"] == "rotation" and name in mapped)
                or (target["path"] == "translation" and name == "Pelvis")):
            samplers.append(clip["samplers"][channel["sampler"]])
            channels.append({**channel, "sampler":len(samplers)-1})
    expected = {(name,"rotation") for name in mapped}|{("Pelvis","translation")}
    actual = {(doc["nodes"][c["target"]["node"]]["name"],c["target"]["path"]) for c in channels}
    if actual != expected or len(channels) != len(expected):
        fail(f"Incomplete export channels: {expected-actual}")
    clip["channels"], clip["samplers"] = channels, samplers
    # Unreferenced binary accessors are harmless. Keep their offsets stable.
    payload = json.dumps(doc,separators=(",",":"),allow_nan=False).encode()
    payload += b" " * (-len(payload)%4)
    binary = raw[20+length:]
    path.write_bytes(struct.pack("<4sIII4s",b"glTF",2,20+len(payload)+len(binary),len(payload),b"JSON")
                     +payload+binary)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("--inspect",action="store_true")
    parser.add_argument("--profile",default="common")
    parser.add_argument("--armature")
    parser.add_argument("--action")
    parser.add_argument("--name",default="ImportedMotion")
    parser.add_argument("--out",type=Path)
    parser.add_argument("--fps",type=int,choices=range(12,121),default=60,metavar="12..120")
    parser.add_argument("--crop",type=float,nargs=2,metavar=("FIRST","LAST"))
    parser.add_argument("--loop",action="store_true")
    parser.add_argument("--blend",type=float,default=.15)
    parser.add_argument("--forward",choices=AXES)
    parser.add_argument("--alignment",choices=["rest","direction"])
    parser.add_argument("--bvh-forward",default="-Z")
    parser.add_argument("--bvh-up",default="Y")
    parser.add_argument("--scale",type=float,help="Explicit source Blender world units to target metres.")
    parser.add_argument("--height-offset",type=float,default=0.,help="Static vertical pelvis correction in target metres.")
    parser.add_argument("--fingers",action="store_true")
    parser.add_argument("--kaykit-split-hands", action="store_true",
                        help="Collapse each KayKit wrist/weighted-hand chain in the forearm frame.")
    parser.add_argument("--planar",choices=["detrend","lock"],default="detrend")
    parser.add_argument("--root-yaw",choices=["extract","keep"],default="extract")
    parser.add_argument("--trajectory",action="store_true")
    parser.add_argument("--animation-only", action="store_true", help="Skip the optional editable Blender file for batch packaging.")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    if bpy.app.version != (4,3,2):
        fail("Use Blender 4.3.2 for reproducible conversion.")
    if args.kaykit_split_hands and args.fingers:
        fail("KayKit split hand mode does not map articulated finger tracks.")
    if args.crop and not all(math.isfinite(v) for v in args.crop):
        fail("Crop bounds must be finite.")
    if args.scale is not None and (not math.isfinite(args.scale) or args.scale<=0):
        fail("Scale must be positive and finite.")
    if not math.isfinite(args.height_offset):
        fail("Height offset must be finite.")
    if not math.isfinite(args.blend) or args.blend<0:
        fail("Blend must be nonnegative and finite.")
    if not args.inspect and (args.out is None or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]{0,63}",args.name)):
        fail("Specify a new --out directory and an ASCII --name.")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    source_path = args.source.resolve(strict=True)
    sidecars = dependencies(source_path)
    source, action, objects = load_source(source_path,args)
    if args.inspect:
        return
    profile_data, profile_hash = profile(args.profile)
    target_profile, target_profile_hash = profile("traveler")
    target_path = PROJECT/"avatar/TravelFar.glb"
    bpy.ops.import_scene.gltf(filepath=str(target_path), bone_heuristic="BLENDER")
    rig, = [obj for obj in bpy.data.objects if obj.type=="ARMATURE" and obj not in objects]
    if len(rig.data.bones) != 80 or not rig.matrix_world.is_identity:
        fail("Expected the preserved 80-bone Traveler target and identity object transform.")
    target_map = resolve(rig,target_profile["bones"],target_profile["bones"],args.fingers,"-Y")
    source_map = resolve(source,profile_data["bones"],target_map,args.fingers,
                         args.forward or profile_data["forward"])
    if profile_data.get("palm_alignment"):
        required = {name for key,name in source_map.items() if key not in BODY and key != "Root"}
        keyed = {curve.data_path for curve in action.fcurves if curve.data_path.endswith(
            (".rotation_euler", ".rotation_quaternion", ".rotation_axis_angle"))}
        missing = sorted(name for name in required if not any(
            source.pose.bones[name].path_from_id() + "." + channel in keyed
            for channel in ("rotation_euler", "rotation_quaternion", "rotation_axis_angle")))
        if len(required) != 30 or missing:
            fail(f"Expected all thirty source finger rotations, missing: {missing}")
    clip_name = action.name
    output, report, trajectory = bake(args,profile_data,source,action,source_map,rig,target_map)
    source_nodes = sorted(objects,key=lambda obj:len(obj.children_recursive),reverse=False)
    for obj in source_nodes:
        bpy.data.objects.remove(obj,do_unlink=True)
    for act in list(bpy.data.actions):
        if act != output:
            bpy.data.actions.remove(act)
    output.name = args.name
    # glTF can create a hidden bone-display mesh as well as the four target
    # skin meshes. Keep only those skins and the editable target armature.
    body_names = {"Silk","Locks","Skin","Blink"}
    if {obj.name for obj in rig.children if obj.type=="MESH"} != body_names:
        fail("Expected exactly four target skin meshes.")
    for obj in list(bpy.data.objects):
        if obj != rig and not (obj.parent == rig and obj.name in body_names):
            bpy.data.objects.remove(obj,do_unlink=True)
    # Dropping source objects does not immediately remove their datablocks.
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    scene = bpy.context.scene
    scene.render.fps, scene.render.fps_base = args.fps,1.
    scene.frame_start, scene.frame_end = 0,report["frames"]-1
    scene.frame_set(0)
    out = args.out.resolve()
    if out.is_relative_to(PROJECT) and not out.is_relative_to(PROJECT/"build"):
        fail("Use an external output directory or an ignored build/ subdirectory.")
    out.mkdir(parents=True,exist_ok=False)
    if out.is_relative_to(PROJECT/"build"):
        (PROJECT/"build/.gdignore").touch()
    glb = out/(args.name+".glb")
    exported = {target_map[key] for key in target_map.keys() & source_map.keys()}
    export_glb(glb,rig,exported)
    if not args.animation_only:
        bpy.ops.wm.save_as_mainfile(filepath=str(out/(args.name+".blend")),compress=True)
    source_hash = digest(source_path)
    provenance = json.loads((HERE/"sources.json").read_text()).get(source_hash)
    if provenance and clip_name not in provenance["reviewed_clips"]:
        provenance = None
    report.update(schema=SCHEMA, name=args.name, clip=clip_name,
                  source_file=args.source.name, source_sha256=source_hash, provenance=provenance,
                  source_sidecars_sha256=sidecars,
                  target_sha256=digest(target_path), target_profile_sha256=target_profile_hash,
                  source_profile_sha256=profile_hash,
                  source_map=source_map, target_map=target_map,
                  exported_bones=sorted(exported), glb_sha256=digest(glb),
                  forward=args.forward or profile_data["forward"],
                  bvh_axes=[args.bvh_forward,args.bvh_up] if args.source.suffix.lower()==".bvh" else None)
    if args.trajectory:
        report["removed_root_trajectory"] = trajectory
    (out/(args.name+".json")).write_text(json.dumps(report,indent=2,allow_nan=False)+"\n")
    print("RETARGET",args.name,report["frames"],"samples",len(exported),"bones",glb)


if __name__ == "__main__":
    main()
