extends SceneTree
func _initialize() -> void:
	run.call_deferred()

func touch(p: Vector2, down: bool, id: int = 0) -> void:
	var e := InputEventScreenTouch.new()
	e.position = p
	e.pressed = down
	e.index = id
	root.push_input(e,true)

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await process_frame
	var screen := root.get_visible_rect().size
	var tap := Vector2(screen.x/2,screen.y-62)
	touch(tap,true)
	touch(tap,false)
	await process_frame
	if not current_scene.changed or not root.get_camera_3d():
		quit(1)
		return
	print("PASS startup and tap")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		quit(root.get_texture().get_image().save_png("res://build/phase0.png"))
	else:
		quit()
