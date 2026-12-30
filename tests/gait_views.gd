extends "res://tests/movement.gd"
# Fixed cutaways for motion_reel.gd input. Does not rotate the input basis.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	var hud := current_scene.controls as Control
	var stick: Vector2 = hud.center()
	current_scene.change_distance(-200)
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	eye.fov = 48.
	eye.current = true
	var folder := "res://build/angles"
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
		# World-space cutaways, without changing the gameplay camera or input.
		var view := Vector3.RIGHT if i<47 or (i>=64 and i<81) else Vector3.BACK
		if i>=92 and i<102:
			view = Vector3.LEFT
		if i>=125 and i<181:
			view = Vector3.RIGHT
		var aim: Vector3 = current_scene.player.position+Vector3.UP*.94
		eye.position = aim + view*2.65 + Vector3.UP*.16
		eye.look_at(aim)
		await RenderingServer.frame_post_draw
		if i%15==0:
			print(i," ",current_scene.player.position," ",current_scene.model.motion.state)
		if root.get_texture().get_image().save_png(folder+"/%04d.png"%i)!=OK:
			quit(1)
			return
	quit()
