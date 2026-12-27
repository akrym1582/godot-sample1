extends "res://tests/movement.gd"

func shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	check(await capture(id),id)
	print("Pose ",current_scene.model.motion.playback.get_current_node()," at ",current_scene.player.position)

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	var arm := current_scene.arm as SpringArm3D
	var cam := root.get_camera_3d()
	var hud := current_scene.controls as Control
	current_scene.model.rotation.y = 0
	arm.spring_length = 2.7
	arm.rotation.x = -.11
	await frames(4)
	await shot("front")
	current_scene.model.rotation.y = PI
	await frames(3)
	await shot("back")
	current_scene.model.rotation.y = PI/2
	await frames(3)
	await shot("side")
	current_scene.model.rotation.y = -.68
	await frames(3)
	await shot("quarter")
	current_scene.model.rotation.y = 0
	arm.position.y = 1.53
	arm.rotation.x = 0
	cam.fov = 13
	await frames(3)
	await shot("portrait")
	var actor := current_scene.model as Node3D
	actor.elapsed = 1.78
	await shot("blink")
	await frames(14)
	current_scene.model.rotation.y = -1.21
	await frames(2)
	await shot("profile")
	cam.fov = 54
	arm.position.y = 1.2
	arm.rotation.x = -.11
	touch(hud.center(),true,2)
	drag(hud.center()+Vector2.RIGHT*68,2)
	await frames(16)
	await shot("walk")
	touch(hud.dash_center(),true,3)
	await frames(14)
	await shot("run")
	touch(hud.jump_center(),true,4)
	touch(hud.jump_center(),false,4)
	await frames(17)
	await shot("jump")
	touch(hud.center(),false,2)
	touch(hud.dash_center(),false,3)
	await frames(40)
	await shot("land")
	current_scene.home()
	await frames(5)
	await shot("travel")
	quit(1 if failed else 0)
