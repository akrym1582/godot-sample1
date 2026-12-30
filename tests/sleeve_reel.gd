extends "res://tests/movement.gd"

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	var hud: Control = current_scene.controls
	var origin: Vector2 = hud.center()
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	var folder := "res://build/motion"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in 390:
		match i:
			6,177,294: touch(origin+Vector2.UP*65,true,1)
			160,265,360: touch(origin,false,1)
			230: drag(origin+Vector2.RIGHT*65,1)
			310: touch(hud.dash_center(),true,2)
			346: touch(hud.dash_center(),false,2)
		if i==45:
			current_scene.change_distance(-200)
			eye.current = true
		var aim: Vector3 = current_scene.player.position+Vector3.UP*.94
		var offset := Vector3(0,.15,3.07)
		if i>=82: offset.z = -3.07
		if i>=123: offset = Vector3(3.04,.05,-.55)
		if i>=177 and i<294:
			aim.y += .17
			offset = Vector3(1.49,.03,-.46) if i<230 else Vector3(.74,.09,1.55)
		if i>=294: offset = Vector3(3.16,.0,-.28)
		eye.fov = 43.
		eye.position = aim+offset
		eye.look_at(aim)
		await RenderingServer.frame_post_draw
		if i%10==0: print("World ",i," ",current_scene.player.position)
		if root.get_texture().get_image().save_png(folder+"/%04d.png"%i)!=OK:
			quit(1)
			return
	quit()
