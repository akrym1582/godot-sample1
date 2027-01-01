extends "res://tests/underarm_probe.gd"

const Section = preload("res://avatar/cuff.gd")

func pack(a: Vector3) -> Array:
	return [a.x,a.y,a.z]

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["near","far"] or not args.has("--continuous-sleeve-study"):
		push_error("Use near|far output.jsonl --continuous-sleeve-study")
		quit(1)
		return
	var near := args[0]=="near"
	var out := FileAccess.open(args[1],FileAccess.WRITE)
	if not out:
		push_error("Cannot write routes")
		quit(1)
		return
	var game = start_game(Registry.read().models[8],near)
	var hud = game.controls
	await frames(20)
	if not hud.automatic:
		touch(hud.mode_button().get_center(),true,4)
		touch(hud.mode_button().get_center(),false,4)
	for tick in 360:
		if tick==15: touch(hud.center()+Vector2.UP*42,true,1)
		if tick==102: drag(hud.center()+Vector2.UP*68,1)
		if tick==228: drag(hud.center()+Vector2.DOWN*68,1)
		if tick in [250,269,278]:
			touch(hud.jump_center(),true,2)
			touch(hud.jump_center(),false,2)
		if tick==311: touch(hud.center(),false,1)
		await physics_frame
		if tick%4!=0 and (tick<224 or tick>246):
			continue
		var coat = game.model.coat
		var surface = coat.continuous
		var pin := {}
		var opening := {}
		var axes := []
		var limbs := []
		for side in 2:
			var span: Vector2i = surface.active_range[side]
			var frame: Transform3D = coat.cuff_ring.sleeve[side]
			var wrist: Vector3 = frame*Section.WRIST[side]
			var elbow: Vector3 = frame*Section.ELBOW[side]
			axes.append(pack((wrist-elbow).normalized()))
			var model = game.model.motion
			var shoulder: Vector3 = model.pose_space.get_bone_global_pose(model.ids["ArmL" if side==0 else "ArmR"]).origin
			limbs.append([pack(shoulder),pack(elbow),pack(wrist)])
			for i in range(span.x,span.y):
				if surface.pin_sites[i]>=0:
					pin[str(i)]=pack(surface.target[i])
				elif surface.cuff_sites[i]:
					opening[str(i)]=pack(frame*surface.rest[i])
		out.store_line(JSON.stringify({"tick":tick,"pin":pin,"open":opening,"axis":axes,"limb":limbs}))
	out.close()
	quit()
