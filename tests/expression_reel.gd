extends "res://tests/movement.gd"

# One continuous shot at --fixed-fps 30. No changes to the expression clock.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	var arm := current_scene.arm as SpringArm3D
	var camera := root.get_camera_3d()
	arm.spring_length = 2.7
	arm.position.y = 1.614
	arm.rotation.x = 0
	var path := "res://build/expression"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	for i in 210:
		var turn := smoothstep(53,114,i)-smoothstep(116,183,i)
		current_scene.model.rotation.y = -.14-1.64*turn+.17*sin(i*.026)
		camera.fov = 7.8+6.2*turn+9.*smoothstep(172,209,i)
		arm.position.y = 1.614-.087*turn-.096*smoothstep(172,209,i)
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(path+"/%04d.png"%i)!=OK:
			quit(1)
			return
	quit()
