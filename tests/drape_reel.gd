extends "res://tests/movement.gd"

# Keep the camera parallel to the path, never to the moving hand.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(40)
	var hud: Control = current_scene.controls
	var origin: Vector2 = hud.center()
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	current_scene.change_distance(-200)
	eye.fov = 40.
	eye.current = true
	var folder := "res://build/drape"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in 180:
		match i:
			12,90: touch(origin+Vector2.UP*65,true,1)
			53,142: touch(origin,false,1)
			116: drag(origin+Vector2.RIGHT*65,1)
		await frames(2)
		if "--sample" in OS.get_cmdline_user_args() and i not in [10,16,20,24,28,32,36,40,44,48,52,55,59,66,94,98,102,106,110,114,119,122,125,130,142,148,156]:
			continue
		var aim: Vector3 = current_scene.player.position+Vector3.UP*.93
		var offset := Vector3(1.68,.05,-.43)
		if i>=78: offset = Vector3(-1.94,.1,.12)
		eye.position = aim+offset
		eye.look_at(aim)
		RenderingServer.force_draw(false,1./30.)
		print("FRAME ",i," ",current_scene.player.position)
		if root.get_texture().get_image().save_png(folder+"/%04d.png"%i)!=OK:
			quit(1)
			return
	quit()
