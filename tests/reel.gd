extends "res://tests/movement.gd"

# Record game frames at --fixed-fps 30. Orbit the camera before touching the stick.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(10)
	var arm := current_scene.arm as SpringArm3D
	var hud := current_scene.controls as Control
	var camera := root.get_camera_3d()
	arm.spring_length = 2.7
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/reel"))
	for i in 180:
		var u := smoothstep(10,62,i)
		if i < 62:
			current_scene.model.rotation.y = PI*u
		arm.position.y = lerpf(1.53,1.2,u)
		arm.rotation.x = -.11*u
		camera.fov = lerpf(15,54,u)
		match i:
			62:
				touch(hud.center(),true,1)
				drag(hud.center()+Vector2.RIGHT*66,1)
			96:
				touch(hud.dash_center(),true,2)
			108:
				touch(hud.jump_center(),true,3)
			110:
				touch(hud.jump_center(),false,3)
			132:
				touch(hud.dash_center(),false,2)
				drag(hud.center()+Vector2.UP*66,1)
			161:
				touch(hud.center(),false,1)
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png("res://build/reel/%04d.png"%i)!=OK:
			quit(1)
			return
	quit()
