extends "res://tools/single_humanoid/single_traveler.gd"

const Registry := preload("res://motion_lab/model_registry.gd")
const JumpWrists := preload("res://avatar/jump_wrists.gd")
var registration := {}
const WALK := preload("res://avatar/humanoid/Female1Walk.res")
const FLIGHT := preload("res://avatar/humanoid/Female1Flight.res")
const TOUCHDOWN := preload("res://avatar/humanoid/Female1Touchdown.res")

func _ready() -> void:
	if registration.is_empty():
		registration = Registry.default_model()
	if registration.is_empty():
		get_tree().quit(1)
		return
	var path: String = registration.cloth_profile
	cloth_profile = Profiles.standard() if path==Profiles.BASE_PATH else Profiles.read(path)
	if not cloth_profile:
		get_tree().quit(1)
		return
	hanging_sleeve = cloth_profile.inertial_sleeve and registration.get("hanging_sleeve",false)
	free_sleeve = hanging_sleeve and registration.get("free_sleeve",false)
	native_bag=registration.id=="traveler-pocket-d"
	super._ready()
	if native_bag and (not coat or not coat.continuous or not coat.continuous.sweep_faces):
		push_error("D native sleeve unavailable")
		get_tree().quit(1)
		return
	if coat:
		coat.underarm_drape = cloth_profile.inertial_sleeve and registration.get("underarm_drape",false)

func load_body(near: bool) -> Node3D:
	var path: String = registration["near" if near else "far"]
	var scene := load(path) as PackedScene
	if not scene:
		push_error("Missing registered model: "+path)
		get_tree().quit(1)
		return null
	var body := scene.instantiate()
	if not body is Node3D:
		body.free()
		push_error(registration.id+": registered body scene must have a 3D root")
		get_tree().quit(1)
		return null
	var entry := registration.duplicate()
	entry["required_colliders"] = cloth_profile.collision_roles.values()
	var problem := Registry.body_error(body,near,entry)
	if not problem.is_empty():
		body.free()
		push_error(registration.id+": "+problem)
		get_tree().quit(1)
		return null
	return body

func body_pair_error(far: Node3D, near: Node3D) -> String:
	return Registry.lod_bind_error(far,near)

func make_motion() -> Motion:
	var result := super.make_motion()
	result.jump_wrists = JumpWrists.new(result.pose_space,result.ids)
	if result.actions and "--authored-walk" not in OS.get_cmdline_user_args():
		result.actions.add_clip(&"Female1Walk",WALK)
	if result.actions and "--authored-air" not in OS.get_cmdline_user_args():
		result.actions.add_clip(&"Female1Flight",FLIGHT)
		result.actions.add_clip(&"Female1Touchdown",TOUCHDOWN)
	return result

func full_cloth() -> bool:
	return true
