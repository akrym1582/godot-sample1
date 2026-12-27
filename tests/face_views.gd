extends "res://tests/movement.gd"

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	var arm := current_scene.arm as SpringArm3D
	var camera := root.get_camera_3d()
	arm.spring_length = 2.7
	arm.position.y = 1.618
	arm.rotation.x = 0
	camera.fov = 6.85
	for view in [["front",0.],["three",-.56],["profile",-1.35],["hair",-2.2],["blink",0.],["eyes",0.],["closed-angle",-.61],["half",0.]]:
		current_scene.model.rotation.y = view[1]
		await frames(3)
		var actor := current_scene.model as Node3D
		actor.skin.set_shader_parameter("blink",0.)
		actor.elapsed = 1.80 if view[0] in ["blink","closed-angle"] else 0.45
		if view[0]=="half":
			actor.elapsed = 1.743
		if view[0]=="eyes":
			camera.fov = 3.25
			arm.position.y = 1.626
		await frames(1)
		await RenderingServer.frame_post_draw
		check(await capture("face-"+view[0]),view[0])
	quit(1 if failed else 0)
