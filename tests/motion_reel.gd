extends "res://tests/movement.gd"

# Render with --fixed-fps 30 --resolution 960x540. A single sequence of touch
# events for both cameras. The closer take uses the game's pinch zoom limit.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	var hud := current_scene.controls as Control
	var stick: Vector2 = hud.center()
	var close := "--close" in OS.get_cmdline_user_args()
	if close:
		current_scene.change_distance(-200)
		current_scene.arm.position.y = 1.16
		current_scene.arm.rotation.x = -.08
	var folder := "res://build/"+("detail" if close else "phone")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in 255:
		match i:
			12: touch(stick+Vector2.RIGHT*65,true,1)
			64: touch(hud.dash_center(),true,2)
			96: touch(hud.dash_center(),false,2)
			102: drag(stick+Vector2(-51,-51),1)
			125: drag(stick+Vector2.UP*65,1)
			148: touch(hud.jump_center(),true,3)
			150: touch(hud.jump_center(),false,3)
			181: drag(stick+Vector2.LEFT*65,1)
			207: touch(stick,false,1)
		await RenderingServer.frame_post_draw
		if i%15==0:
			print(i," ",current_scene.player.position," ",current_scene.model.motion.state)
		if root.get_texture().get_image().save_png(folder+"/%04d.png"%i)!=OK:
			quit(1)
			return
	quit()
