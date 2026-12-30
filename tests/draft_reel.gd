extends "res://tests/movement.gd"

# Keep the camera parallel to the path, never to the moving hand.
func run() -> void:
	Engine.physics_ticks_per_second = 60
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(40)
	var hud: Control = current_scene.controls
	var origin: Vector2 = hud.center()
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	current_scene.change_distance(-200)
	eye.fov = 38.
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.current = true
	var folder := "res://build/draft"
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
		print("FLIGHT ",i," ",current_scene.player.position," ",current_scene.player.velocity.y," ",current_scene.player.is_on_floor())
		for shot in (2 if i>=96 and i<140 else 1):
			var center:=Vector3.UP*.99
			var offset:=Vector3(-1.15,.04,-3.65)
			if i>=53: offset=Vector3(3.39,.12,-1.57)
			if i>=95: offset=Vector3(-3.0,.12,-2.35)
			if i>=140: offset=Vector3(-1.2,.06,3.6)
			if shot:
				center=Vector3.UP*.90
				offset=Vector3(-1.6,.08,-.86)
			var aim:Vector3=current_scene.player.position+center
			eye.position=aim+offset
			eye.look_at(aim)
			eye.force_update_transform()
			RenderingServer.force_draw(false,1./30.)
			if root.get_texture().get_image().save_jpg(folder+"/%d-%04d.jpg"%[shot,i],.94)!=OK:
				quit(1)
				return
	quit()
