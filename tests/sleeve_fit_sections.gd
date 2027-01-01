extends "res://tests/cloth_transfer.gd"
## Capture complete skin/draw faces and physical triangles on identical poses.

const SAMPLE_TICKS := [149,203,218,246,254,260,267,291,342]
const PHOTO_TICKS := [149,203,254,267,342]
const VIEWS := [PI, PI*.5, 0.]

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var prefix := args[0]
	var near := args[1]=="near"
	var contour := args.has("--sleeve-outline")
	var game := start_game(Registry.read().models[8],near)
	var actor=game.model
	var sleeve=actor.coat.continuous
	if not sleeve:
		push_error("Enable the local sleeve study for the section capture.")
		quit(1)
		return
	var coverage=preload("res://tests/arm_coverage.gd").new(actor,near,true,true)
	var hud=game.controls
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.current=true
	camera.fov=28.
	hud.get_parent().modulate.a=0.
	RenderingServer.render_loop_enabled=false
	var draw_photos := near and DisplayServer.get_name()!="headless"
	for tick in 345:
		if tick in [150,235]:
			touch(hud.center()+Vector2.UP*42,tick==150,1)
		if tick in [240,241,258,259]:
			touch(hud.get_global_transform_with_canvas()*hud.jump_center(),tick in [240,258],3)
		await physics_frame
		if tick not in (PHOTO_TICKS if contour else SAMPLE_TICKS):
			continue
		var joints := PackedVector3Array()
		for side in ["Left","Right"]:
			for joint in ["UpperArm","LowerArm","Hand"]:
				joints.append(actor.rig.get_bone_global_pose(actor.rig.find_bone(side+joint)).origin)
		var status: Array = actor.panel_status()
		check(status.size()==5 and status[0]=="panel-sweep-v1","native sleeve for section")
		var vertices:Array = coverage.sample(actor)
		if not contour:
			dump(prefix+str(tick),[joints,vertices[0],coverage.skin[12],vertices[2],coverage.cloth[12],
				sleeve.pos,sleeve.triangles])
		print("CROSS ",tick," ",joints," ",status)
		if draw_photos and tick in PHOTO_TICKS:
			var focus:Vector3=game.player.global_position+Vector3.UP*1.22
			for view in VIEWS.size():
				camera.position=focus+Vector3(0,.05,2.55).rotated(Vector3.UP,actor.rotation.y+VIEWS[view])
				camera.look_at(focus)
				camera.force_update_transform()
				if contour and view==2:
					var projected := []
					for points in [joints, vertices[0], vertices[2], sleeve.pos]:
						var pixels := PackedVector2Array()
						for point: Vector3 in points:
							pixels.append(camera.unproject_position(actor.to_global(point)))
						projected.append(pixels)
					dump(prefix+str(tick)+".outline",
						[projected[0],projected[1],projected[2],projected[3],coverage.segments])
				RenderingServer.force_draw()
				root.get_texture().get_image().save_jpg(prefix+str(tick)+"-"+str(view)+".jpg",.92)
	quit(int(failed))
