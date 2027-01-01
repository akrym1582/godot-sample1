extends "res://tests/cloth_transfer.gd"
## Load staged PackedScenes through actual game registration. Existing gameplay
## and Motion Lab clips stay in use. The editable canonical Actions export
## is also loaded on its own to check its named tracks.

func run() -> void:
	var folder := master_folder()
	if folder.is_empty():
		push_error("Pass --master-export=<directory with PackedScenes and Actions.glb>.")
		quit(1)
		return
	var source := preload("res://tools/humanoid_study/rig_bridge.gd").open_glb(folder.path_join("Actions.glb"))
	if not source:
		push_error("Cannot load the staged authored actions.")
		quit(1)
		return
	var player := source.get_node_or_null("AnimationPlayer") as AnimationPlayer
	check(player != null and player.get_animation_list().size()==8,"eight editable authored actions import")
	source.free()
	if failed:
		quit(1)
		return
	await super.run()

func master_folder() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--master-export="):
			return arg.trim_prefix("--master-export=")
	return ""

func start_game(entry: Dictionary, near: bool) -> Node:
	var registration := entry.duplicate(true)
	registration.near = master_folder().path_join("Traveler.scn")
	registration.far = master_folder().path_join("TravelFar.scn")
	var game := super.start_game(registration,near)
	check(game.model.rig.get_bone_count()==91,"staged registered game skeleton")
	check(game.model.meshes[3].mesh.get_blend_shape_count()==1,"staged game Blink morph")
	return game
