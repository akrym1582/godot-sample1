extends "res://tools/single_humanoid/tailored_view.gd"

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var output := args[0]
	var single := args.has("--near-single")
	var packed := args[1]
	if not ClassDB.class_exists("SleevePanel"):
		var result := GDExtensionManager.load_extension(args[2])
		if result!=GDExtensionManager.LOAD_STATUS_OK:
			push_error("Native extension status %s" % result)
			quit(1)
			return
	var entry := Registry.default_model()
	if entry.is_empty() or entry.id!="traveler-pocket-d":
		push_error("Tailored D registration missing")
		quit(1)
		return
	entry = entry.duplicate(true)
	entry.near = packed.path_join("Traveler.scn")
	entry.far = packed.path_join("TravelFar.scn")
	var game := start_game(entry,true)
	var actor: Node3D = game.model
	game.set_physics_process(false)
	actor.rig.reset_bone_poses()
	actor.rig.force_update_all_bone_transforms()
	actor.meshes[3].set_blend_shape_value(0,0.)
	var raw: Node3D = (ResourceLoader.load(entry.near) as PackedScene).instantiate()
	actor.add_child(raw)
	var rig: Skeleton3D = raw.get_node("Skeleton3D")
	rig.reset_bone_poses()
	rig.force_update_all_bone_transforms()
	var eye := Camera3D.new()
	game.add_child(eye)
	eye.fov = 36.
	eye.make_current()
	game.controls.get_parent().modulate.a = 0.
	RenderingServer.render_loop_enabled = false
	for mesh: MeshInstance3D in actor.meshes:
		mesh.hide()
	actor.coat.hide()
	actor.tube.hide()
	await process_frame
	await process_frame
	for i in LOOKS.size():
		aim(eye,actor,LOOKS[i])
		if i==0:
			print("RAW")
			bounds(actor,eye,rig.get_node("Silk"),true)
		photo(output.path_join("raw-%s.jpg" % i))
	bend(rig)
	await process_frame
	aim(eye,actor,PI*.5)
	photo(output.path_join("bend-raw.jpg"))
	raw.queue_free()
	for mesh: MeshInstance3D in actor.meshes:
		mesh.show()
	actor.coat.show()
	actor.tube.show()
	for tick in 120:
		actor.tube.step(actor.motion,1./60.,0.)
		actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./60.)
	await process_frame
	await process_frame
	var status: Array = actor.panel_status()
	print("STILL ",status)
	check(status.size()==5 and status[0]=="panel-sweep-v1" and status[1]>=100 and status[3]>=100,"live matched frame")
	for i in LOOKS.size():
		aim(eye,actor,LOOKS[i])
		if i==0:
			print("ENGINE")
			bounds(actor,eye,actor.coat.mesh,true)
		photo(output.path_join("settled-%s.jpg" % i))
	if args.has("--stills-only"):
		var sun := game.island.find_children("*","DirectionalLight3D",false,false)[0] as DirectionalLight3D
		aim(eye,actor,0.)
		photo(output.path_join("fixed-sun.jpg"))
		sun.light_energy *= .25
		sun.shadow_enabled = false
		photo(output.path_join("fixed-muted-light.jpg"))
		eye.fov = 54.
		photo(output.path_join("fixed-wide-fov.jpg"))
		quit(int(failed))
		return
	actor.rig.reset_bone_poses()
	# Same actor in the ordinary camera and real island illumination.
	game.camera.make_current()
	game.controls.get_parent().modulate.a=1.
	game.set_process(true)
	game.set_physics_process(true)
	if single:
		game.distance=2.7
		game.update_zoom()
	var hud=game.controls
	await frames(36)
	photo(output.path_join("play-idle.jpg"))
	var front := FileAccess.open(output.path_join("front.mjpg"),FileAccess.WRITE)
	var side := FileAccess.open(output.path_join("side.mjpg"),FileAccess.WRITE)
	var touch_space: Transform2D = hud.get_global_transform_with_canvas()
	var center: Vector2 = hud.center()
	if not hud.automatic:
		var mode: Vector2 = hud.mode_button().get_center()
		touch(touch_space*mode,true,4)
		touch(touch_space*mode,false,4)
	var launches := 0
	var peak := 0.
	var before_y := 0.
	for tick in 342:
		if tick==1: touch(touch_space*(center+Vector2.UP*68),true,1)
		if tick==89: drag(touch_space*(center+Vector2.DOWN*68),1)
		if tick==108 or (not single and tick in [126,138]):
			var tap: Vector2 = touch_space*hud.jump_center()
			touch(tap,true,2)
			touch(tap,false,2)
		if tick==154: touch(touch_space*center,false,1)
		await physics_frame
		var velocity: Vector3 = game.player.velocity
		peak=maxf(peak,Vector2(velocity.x,velocity.z).length())
		if velocity.y>3. and velocity.y-before_y>2.: launches+=1
		before_y=velocity.y
		if tick%3==0:
			eye.make_current()
			var standpoint: Vector3=actor.global_position+Vector3.UP*1.05
			for view in 2:
				eye.global_position=standpoint+(Vector3(0,.1,3.1) if view==0 else Vector3(3.1,.1,0))
				eye.look_at(standpoint)
				eye.force_update_transform()
				RenderingServer.force_draw()
				(front if view==0 else side).store_buffer(root.get_texture().get_image().save_jpg_to_buffer(.74))
	front.close()
	side.close()
	print("LIVE ",actor.panel_status()," bones ",actor.rig.get_bone_count()," launches ",launches," speed ",peak," far ",not actor.close)
	check(launches==(1 if single else 2) and actor.close==single and peak>=10.99 and game.player.is_on_floor() and game.player.velocity.length()<.05,"play movement including settled landing")
	quit(int(failed))
