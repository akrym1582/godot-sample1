extends "res://tests/cloth_transfer.gd"
## Fixed-body visual split plus actual island touch replay for Tailored D.
const LOOKS := [0., .60, PI*.5, PI]
const FOCUS := Vector3(0.,1.12,0.)
const DISTANCE := 2.65

func photo(path: String) -> void:
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg(path, .94)

func aim(camera: Camera3D, actor: Node3D, angle: float) -> void:
	camera.global_position = actor.to_global(FOCUS+Vector3(.0,.045,DISTANCE).rotated(Vector3.UP,angle))
	camera.look_at(actor.to_global(FOCUS))
	camera.force_update_transform()

func bounds(actor: Node3D, camera: Camera3D, mesh: MeshInstance3D, posed: bool) -> void:
	var geometry := mesh.bake_mesh_from_current_skeleton_pose() if posed else mesh.mesh
	if not geometry:
		return
	var points: PackedVector3Array = geometry.surface_get_arrays(0)[0]
	for side in [-1.,1.]:
		var widths := PackedFloat32Array()
		var screen_center := camera.unproject_position(actor.to_global(FOCUS)).x
		for height in [1.29,1.20,1.11]:
			var right := .0
			for p in points:
				var q: Vector3 = actor.to_local(mesh.to_global(p))
				if absf(q.y-height)<.014 and side*q.x>.09 and absf(q.x)<.46:
					right=maxf(right,side*(camera.unproject_position(actor.to_global(q)).x-screen_center))
			widths.append(right)
		print("WIDTH outer pixels side ",side," ",widths)

func bend(elbows: Skeleton3D) -> void:
	for side in ["Left","Right"]:
		var upper := elbows.find_bone(side+"UpperArm")
		var lower := elbows.find_bone(side+"LowerArm")
		var hand := elbows.find_bone(side+"Hand")
		var pose := elbows.get_bone_global_pose(lower)
		var upper_axis := (pose.origin-elbows.get_bone_global_pose(upper).origin).normalized()
		var fore_axis := (elbows.get_bone_global_pose(hand).origin-pose.origin).normalized()
		var forward := Vector3.BACK
		var desired := (forward-upper_axis*upper_axis.dot(forward)).normalized()
		pose.basis = Basis(Quaternion(fore_axis,desired))*pose.basis
		elbows.set_bone_global_pose(lower,pose)
		elbows.force_update_all_bone_transforms()

func pouch(actor: Node3D, label: String) -> void:
	var sleeve = actor.coat.continuous
	for side in 2:
		var span: Vector2i = sleeve.active_range[side]
		var floor := INF
		var front := -INF
		for i in range(span.x,span.y):
			if sleeve.pin_sites[i]>=0 or sleeve.cuff_sites[i]>0:
				continue
			floor=minf(floor,sleeve.pos[i].y)
			front=maxf(front,sleeve.pos[i].z)
		print("POUCH ",label," side ",side," min_y_mm ", floor*1000., " front_z_mm ",front*1000.)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var output := args[0]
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
	bend(actor.rig)
	var relaxation := FileAccess.open(output.path_join("gravity.mjpg"),FileAccess.WRITE)
	aim(eye,actor,PI*.5)
	for tick in 121:
		actor.tube.step(actor.motion,1./60.,0.)
		actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./60.)
		if tick in [0,12,40,120]:
			pouch(actor,str(tick))
			photo(output.path_join("bend-%s.jpg" % tick))
		if tick%3==0:
			await process_frame
			RenderingServer.force_draw()
			relaxation.store_buffer(root.get_texture().get_image().save_jpg_to_buffer(.77))
	relaxation.close()
	actor.rig.reset_bone_poses()
	# Same actor in the ordinary camera and real island illumination.
	game.camera.make_current()
	game.controls.get_parent().modulate.a=1.
	game.set_process(true)
	game.set_physics_process(true)
	var hud=game.controls
	await frames(36)
	photo(output.path_join("play-idle.jpg"))
	var video := FileAccess.open(output.path_join("native-play.mjpg"),FileAccess.WRITE)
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
		if tick in [108,126,138]:
			var tap: Vector2 = touch_space*hud.jump_center()
			touch(tap,true,2)
			touch(tap,false,2)
		if tick==154: touch(touch_space*center,false,1)
		await physics_frame
		var velocity: Vector3 = game.player.velocity
		peak=maxf(peak,Vector2(velocity.x,velocity.z).length())
		if velocity.y>3. and velocity.y-before_y>2.: launches+=1
		before_y=velocity.y
		if tick in [87,103,133,180,341]:
			photo(output.path_join("play-%s.jpg" % tick))
		if tick%3==0:
			RenderingServer.force_draw()
			video.store_buffer(root.get_texture().get_image().save_jpg_to_buffer(.76))
	video.close()
	print("LIVE ",actor.panel_status()," bones ",actor.rig.get_bone_count()," launches ",launches," speed ",peak," far ",not actor.close)
	check(launches==2 and peak>=10.99 and game.player.is_on_floor() and game.player.velocity.length()<.05,"play movement including settled landing")
	quit(int(failed))
