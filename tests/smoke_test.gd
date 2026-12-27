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
	if not await capture("phase0"):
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
