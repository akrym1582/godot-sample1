extends "res://tests/cloth_transfer.gd"
## Compare physical and rendered surfaces for sleeve-to-hakama contacts.

const Audit := preload("res://tests/arm_coverage.gd")
const SAMPLE_TICKS := [18, 63, 128, 149, 230, 232, 234, 255, 316, 419]

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var prefix := args[0]
	var near := args[1]=="near"
	var game := start_game(Registry.read().models[8],near)
	var actor=game.model
	var sleeve=actor.coat.continuous
	var tube=actor.tube
	var audit=Audit.new(actor,near,true)
	var hud=game.controls
	var canvas:Transform2D=hud.get_global_transform_with_canvas()
	var center:Vector2=hud.center()
	var photograph := args.has("--skirt-photos") and DisplayServer.get_name()!="headless"
	var camera: Camera3D
	if photograph:
		camera = Camera3D.new()
		game.add_child(camera)
		camera.current=true
		camera.fov=28.
		game.controls.get_parent().modulate.a=0.
		RenderingServer.render_loop_enabled=false
	touch(canvas*hud.mode_button().get_center(),true,4)
	touch(canvas*hud.mode_button().get_center(),false,4)
	for tick in 420:
		if tick==151: touch(canvas*(center+Vector2.UP*54),true,1)
		if tick==225: drag(canvas*(center+Vector2.DOWN*68),1)
		if tick in [244,262]:
			touch(canvas*hud.jump_center(),true,2)
			touch(canvas*hud.jump_center(),false,2)
		if tick==310: touch(canvas*center,false,1)
		await physics_frame
		if tick not in SAMPLE_TICKS:
			continue
		if photograph and tick in [18,149,419]:
			var focus:Vector3=game.player.global_position+Vector3.UP*1.04
			for view in 2:
				var angle := .44 if view==0 else 1.3
				camera.position=focus+Vector3(0,.05,2.0).rotated(Vector3.UP,actor.rotation.y+angle)
				camera.look_at(focus)
				camera.force_update_transform()
				RenderingServer.force_draw()
				root.get_texture().get_image().save_jpg(prefix+"-"+str(tick)+"-"+str(view)+".jpg",.94)
		var status:Array=actor.panel_status()
		check(status.size()==5 and status[0]=="panel-sweep-v1","native sleeve for skirt sample")
		var skirt:Array=tube.mesh.mesh.surface_get_arrays(0)
		var skirt_points := PackedVector3Array()
		var stride:int=skirt[10].size()/skirt[0].size()
		for i in skirt[0].size():
			var vertex := Vector3.ZERO
			for j in range(i*stride,(i+1)*stride):
				vertex+=(tube.cloth_frames[skirt[10][j]]*skirt[0][i])*skirt[11][j]
			skirt_points.append(vertex)
		var proxy_points := PackedVector3Array()
		for i in tube.pos.size():
			proxy_points.append(tube.cloth_frames[i]*tube.rest[i])
		var garment:Array=audit.sample(actor)
		dump(prefix+"."+str(tick),[garment[2],audit.faces,sleeve.pos,sleeve.triangles,
			skirt_points,skirt[12],proxy_points])
	quit(int(failed))
