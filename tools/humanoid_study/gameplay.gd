extends "res://tests/action_stride.gd"
## Existing gameplay regression entry point with an opt-in canonical display skeleton.
const Bridge := preload("res://tools/humanoid_study/rig_bridge.gd")
var bridge: Bridge

func _initialize() -> void:
	scene_changed.connect(install_view)
	super._initialize()

func install_view() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--canonical="):
			bridge = Bridge.new()
			if not bridge.install(current_scene.model,arg.trim_prefix("--canonical=")):
				push_error("Canonical display rig does not match Traveler")
				quit(1)
				return
			if not process_frame.is_connected(check_view):
				process_frame.connect(check_view)
			return

func check_view() -> void:
	bridge.sync()
	if maxf(bridge.max_pose_difference(),bridge.max_skin_difference())>0.00001:
		push_error("Canonical display pose drift")
		quit(1)
