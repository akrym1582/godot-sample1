extends "res://tests/movement.gd"

# Record 300 frames at 30 fps from a 60 Hz physics session. Keep camera
# cuts and detail changes on the same tick for both motion paths.
func run() -> void:
	if DisplayServer.get_name()=="headless" or Engine.physics_ticks_per_second!=60:
		push_error("Requires a render device and 60 Hz physics")
		quit(1)
		return
	var folder := "user://actions-old/" if "--classic-motion" in OS.get_cmdline_user_args() else "user://actions-new/"
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK:
		quit(1)
		return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	var hud = current_scene.controls
	var stick: Vector2 = hud.center()
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	eye.current = true
	current_scene.set_process(false)
	eye.fov = 49
	for i in 600:
		await physics_frame
		match i:
			50: touch(stick+Vector2.RIGHT*38,true,1)
			51: drag(stick+Vector2.RIGHT*72,1)
			193: touch(hud.dash_center(),true,2)
			270: drag(stick+Vector2.LEFT*62,1)
			319:
				touch(hud.dash_center(),false,2)
				touch(stick,false,1)
			370: touch(stick+Vector2.UP*38,true,1)
			371: drag(stick+Vector2.UP*72,1)
			405,510: touch(hud.jump_center(),true,3)
			408,513: touch(hud.jump_center(),false,3)
			480: touch(stick,false,1)
		var actor = current_scene.model
		var aim: Vector3 = current_scene.player.position+Vector3.UP*.94
		var view := Vector3.BACK
		if (i>=17 and i<33) or (i>=110 and i<166) or (i>=246 and i<270) or (i>=370 and i<405):
			view = Vector3.RIGHT
		if (i>=33 and i<50) or (i>=166 and i<193) or (i>=405 and i<480):
			view = Vector3.LEFT
		if i>=480:
			view = Vector3(0.58,0.,-0.82)
		var far := (i>=166 and i<246) or i>=480
		actor.update_detail(4.8 if far else 2.6)
		eye.position = aim+view*(3.0 if far else 2.3)+Vector3.UP*.125
		eye.look_at(aim)
		if i%2==1:
			continue
		await RenderingServer.frame_post_draw
		if i%30==0:
			print(i," ",current_scene.player.position," ",actor.motion.state," ",actor.close)
		if root.get_texture().get_image().save_jpg(folder+"%04d.jpg"%(i/2),.86)!=OK:
			quit(1)
			return
	quit()
