extends SceneTree
func _initialize() -> void:
	if DisplayServer.get_name()=="headless":
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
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
	var game: Button = current_scene.lab.game
	var target := game.get_global_rect().get_center()
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = target
		click.global_position = target
		click.pressed = pressed
		root.push_input(click,true)
	await scene_changed
	await process_frame
	await physics_frame
	await physics_frame
	if not root.get_camera_3d() or not await capture("village"):
		quit(1)
		return
	var button := Vector2(102,50)
	touch(button,true)
	touch(button,false)
	await process_frame
	await process_frame
	var panel := current_scene.find_child("Notices",true,false) as Control
	var scroll := panel.get_node("Scroll") as ScrollContainer
	var body := scroll.get_node("Text") as Label
	if not body.is_visible_in_tree() or not complete(body.text) or not await capture("licenses"):
		push_error("Missing license screen or content")
		quit(1)
		return
	scroll.scroll_vertical = 1000000
	await process_frame
	if scroll.scroll_vertical <= 0 or not await capture("licenses-end"):
		push_error("Cannot scroll through licenses")
		quit(1)
		return
	touch(button,true)
	touch(button,false)
	await process_frame
	if panel.visible:
		quit(1)
		return
	print("PASS license display, contents, scroll and close")
	quit()

func capture(stem: String) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	await RenderingServer.frame_post_draw
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))!=OK:
		return false
	return root.get_texture().get_image().save_png("res://build/" + stem + ".png") == OK

func complete(value: String) -> bool:
	var components := Engine.get_copyright_info()
	var licenses := Engine.get_license_info()
	if components.size() != 104 or licenses.size() != 19:
		return false
	if not value.contains(Engine.get_version_info().string) or not value.contains(Engine.get_license_text()):
		return false
	for component: Dictionary in components:
		if not value.contains(component.name):
			return false
		for part: Dictionary in component.parts:
			if not value.contains("License: " + part.license):
				return false
			for holder: String in part.copyright:
				if not value.contains("Copyright " + holder):
					return false
	for id: String in licenses:
		if not value.contains(id + "\n" + licenses[id]):
			return false
	return true
