extends "res://avatar/traveler.gd"
## A developer-only Traveler with one human skeleton and the existing cloth solvers.

const Space := preload("res://avatar/pose_space.gd")
const Bridge := preload("res://tools/humanoid_study/rig_bridge.gd")
var folder := ""
var external: Animation
var phase_time := 0.
var blend := 1.
var active_joint := ""
var joint_angle := 0.

func load_body(near: bool) -> Node3D:
	return read_body(folder.path_join("Traveler.glb" if near else "TravelFar.glb"))

static func read_body(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(FileAccess.get_file_as_bytes(path),"",state,
			GLTFDocument.IMPORT_FLAG_USE_NAMED_SKIN_BINDS|GLTFDocument.IMPORT_FLAG_FORCE_DISABLE_MESH_COMPRESSION)!=OK:
		return null
	return doc.generate_scene(state,60,false,false)

func make_motion() -> Motion:
	var reference := FAR.instantiate()
	var old := reference.get_node("Skeleton3D") as Skeleton3D
	var space := Space.new(rig,old,Bridge.new().legacy_to_semantic)
	reference.free()
	return Motion.new(rig,space)

func fit_mount() -> void:
	var id: int = motion.ids.Katana
	var hip: int = motion.ids.Pelvis
	var space := motion.pose_space
	var pose := space.get_bone_global_rest(hip).affine_inverse()*Aoi.MOUNT*space.get_bone_global_rest(id)
	space.set_bone_pose_position(id,pose.origin)
	space.set_bone_pose_rotation(id,pose.basis.get_rotation_quaternion())

func drive_body(dt: float, speed: float, vertical: float, grounded: bool, normal: Vector3, turn: float) -> void:
	super.drive_body(dt,speed,vertical,grounded,normal,turn)
	if external:
		for i in external.get_track_count():
			var id := rig.find_bone(external.track_get_path(i).get_subname(0))
			if id<0:
				continue
			if external.track_get_type(i)==Animation.TYPE_ROTATION_3D:
				var q := external.rotation_track_interpolate(i,phase_time)
				rig.set_bone_pose_rotation(id,rig.get_bone_pose_rotation(id).slerp(q,blend))
			elif external.track_get_type(i)==Animation.TYPE_POSITION_3D:
				var p := external.position_track_interpolate(i,phase_time)
				rig.set_bone_pose_position(id,rig.get_bone_pose_position(id).lerp(p,blend))
	if not active_joint.is_empty():
		var id := rig.find_bone(active_joint)
		if id>=0:
			var rest_q := rig.get_bone_rest(id).basis.get_rotation_quaternion()
			rig.set_bone_pose_rotation(id,rest_q*Quaternion(Vector3.RIGHT,joint_angle))
