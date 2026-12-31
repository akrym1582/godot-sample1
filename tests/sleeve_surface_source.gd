extends "res://tests/underarm_probe.gd"

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		push_error("Pass an existing output directory after --")
		quit(1)
		return
	var island = start_game(Registry.read().models[8],true)
	await frames(12)
	for near in [true,false]:
		island.model.update_detail(2.7 if near else 4.8)
		check(island.model.close==near,"exported the intended rest mesh")
		var arrays: Array = island.model.coat.mesh.mesh.surface_get_arrays(0)
		var points := []
		for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			points.append([p.x,p.y,p.z])
		var lod := "near" if near else "far"
		var file := FileAccess.open(args[0].path_join("render-"+lod+".json"),FileAccess.WRITE)
		if not file:
			check(false,"cannot write the render mesh positions")
			break
		file.store_string(JSON.stringify(points))
		file.close()
	quit(int(failed))
