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
	var folder := "res://build/pleats"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in 210:
		match i:
			6,75,147: touch(origin+Vector2.UP*65,true,1)
			47,129,182: touch(origin,false,1)
			88: touch(hud.dash_center(),true,2)
			103: touch(hud.jump_center(),true,3)
			105: touch(hud.jump_center(),false,3)
			118: touch(hud.dash_center(),false,2)
			168: drag(origin+Vector2.RIGHT*65,1)
		await frames(2)
		var aim: Vector3 = current_scene.player.position+Vector3.UP*.79
		var offset := Vector3(-.14,.06,-1.63)
		if i>=70: offset = Vector3(-1.84,.04,.07)
		if i>=140: offset = Vector3(.25,.05,1.69)
		eye.position = aim+offset
		eye.look_at(aim)
		RenderingServer.force_draw(false,1./30.)
		print("FRAME ",i," ",current_scene.player.position)
		if root.get_texture().get_image().save_jpg(folder+"/%04d.jpg"%i,.96)!=OK:
			quit(1)
			return
	quit()
