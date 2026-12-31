extends "res://tests/action_stride.gd"
const Single := preload("res://tools/single_humanoid/single_traveler.gd")

func start_scene() -> void:
	var folder := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rig-dir="):
			folder = arg.trim_prefix("--rig-dir=")
	if folder.is_empty():
		super.start_scene()
		return
	if not FileAccess.file_exists(folder.path_join("Traveler.glb")) or not FileAccess.file_exists(folder.path_join("TravelFar.glb")):
		push_error("Generate the candidate GLBs first.")
		quit(1)
		return
	var game := load(ProjectSettings.get_setting("application/run/main_scene")).instantiate() as Node3D
	game.model.free()
	var candidate := Single.new()
	candidate.folder = folder
	game.model = candidate
	change_scene_to_node(game)
