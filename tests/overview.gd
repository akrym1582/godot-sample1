extends "res://tests/smoke_test.gd"

# Survey camera for checking layout only. Show the far tree meshes at map scale.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	current_scene.controls.get_parent().hide()
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.current = true
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 290
	camera.position = Vector3(0,260,195)
	camera.look_at(Vector3.ZERO)
	current_scene.island.far_mat.set_shader_parameter("far_end",1000.)
	for child in current_scene.island.generated.get_children():
		if child is MultiMeshInstance3D and child.visibility_range_end==42:
			child.visibility_range_end = 0
	root.world_3d.environment.fog_enabled = false
	root.size = Vector2i(1050,960)
	await process_frame
	await RenderingServer.frame_post_draw
	quit(0 if await capture("overview") else 1)
