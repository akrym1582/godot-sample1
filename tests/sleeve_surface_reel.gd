extends "res://tests/underarm_probe.gd"

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["near","far"]:
		push_error("Usage: -- near|far output-directory [--continuous-sleeve-study]")
		quit(1)
		return
	var index := 8
	var near := args[0]=="near"
	var destination := args[1]
	var result := DirAccess.make_dir_recursive_absolute(destination)
	if result!=OK:
		push_error("Cannot create the capture directory")
		quit(1)
		return
	Engine.physics_ticks_per_second=60
	var game = start_game(Registry.read().models[index],near)
	var hud = game.controls
	hud.get_parent().modulate.a=0.
	var field := Vector2(54.,9.)
	game.player.position=Vector3(field.x,game.island.ground.sample(field)+.05,field.y)
	root.size=Vector2i(780,440)
	await frames(20)
	game.model.update_detail(2.7 if near else 4.8)
	print("REEL_LOD ",near," actual ",game.model.close," verts ",game.model.coat.mesh.mesh.surface_get_array_len(0))
	check(game.model.close==near,"loaded expected render LOD")
	var eye := Camera3D.new()
	game.add_child(eye)
	eye.current=true
	eye.fov=39.
	eye.near=.025
	var center: Vector2 = hud.center()
	if not hud.automatic:
		var mode: Vector2 = hud.mode_button().get_center()
		touch(mode,true,4)
		touch(mode,false,4)
	RenderingServer.render_loop_enabled=false
	for tick in 444:
		game.model.update_detail(2.7 if near else 4.8)
		var t := tick-60
		var aim: Vector3 = game.player.global_position+Vector3.UP*.94
		var side_view := Vector3(-2.28,.20,.35)
		if tick<26:
			side_view=Vector3(2.16,.23,.70)
		elif tick<60:
			side_view=Vector3(-.85,.24,-2.26)
		elif t>=102 and t<228:
			side_view=Vector3(1.55,.45,-2.58)
		elif t>=228:
			side_view=Vector3(2.77,.18,.43)
		var facing: float = game.model.rotation.y
		eye.position=aim+side_view.rotated(Vector3.UP,facing)
		eye.look_at(aim)
		if t==15: touch(center+Vector2.UP*42,true,1)
		if t==102: drag(center+Vector2.UP*68,1)
		if t==228: drag(center+Vector2.DOWN*68,1)
		if t in [250,269,278]:
			touch(hud.jump_center(),true,2)
			touch(hud.jump_center(),false,2)
		if t==311: touch(center,false,1)
		await physics_frame
		if tick%2==0:
			RenderingServer.force_draw()
			var frame := root.get_texture().get_image()
			if frame.save_jpg(destination.path_join("frame-%03d.jpg"%(tick/2)),.87)!=OK:
				check(false,"could not write a comparison frame")
				break
	check(game.model.close==near,"expected LOD stayed active during the reel")
	quit(int(failed))
