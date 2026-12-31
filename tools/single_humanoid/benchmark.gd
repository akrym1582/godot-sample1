extends SceneTree
const Traveler := preload("res://avatar/traveler.gd")
const Candidate := preload("res://tools/single_humanoid/single_traveler.gd")

func _initialize() -> void:
	run.call_deferred()

func p95(samples: Array[float]) -> float:
	samples.sort()
	return samples[int(samples.size()*.95)]

func run() -> void:
	var start_memory := OS.get_static_memory_usage()
	var candidate := Candidate.new()
	var args := OS.get_cmdline_user_args()
	var folder := ""
	for arg in args:
		if arg.begins_with("--rig-dir="):
			folder = arg.trim_prefix("--rig-dir=")
	var actor: Traveler
	if folder.is_empty():
		candidate.free()
		actor = Traveler.new()
	else:
		candidate.folder = folder
		actor = candidate
	root.add_child(actor)
	if not actor.rig or not actor.coat or not actor.tube:
		push_error("Run the benchmark with --wafuku and valid body files.")
		quit(1)
		return
	await process_frame
	var active_memory := OS.get_static_memory_usage()-start_memory
	for near in [false,true]:
		actor.update_detail(2.6 if near else 5.)
		var motion: Array[float] = []
		var cloth: Array[float] = []
		for tick in 170:
			var speed := 2.15 if tick<55 else (8. if tick<110 else 4.4)
			var turn := .1 if tick in range(108,126) else 0.
			actor.position.z += speed/60.
			actor.rotation.y += turn
			var start := Time.get_ticks_usec()
			actor.drive_body(1./60.,speed,0.,true,Vector3.UP,turn)
			var midpoint := Time.get_ticks_usec()
			actor.tube.step(actor.motion,1./60.,0.)
			actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./60.)
			var end := Time.get_ticks_usec()
			if tick>=20:
				motion.append((midpoint-start)/1000.)
				cloth.append((end-midpoint)/1000.)
		print("BENCH ", "stock" if folder.is_empty() else "single"," near=",near,
			" body_bones=",actor.rig.get_bone_count()," skeleton_nodes=",actor.find_children("*","Skeleton3D",true,false).size(),
			" activation_static_delta=",active_memory,
			" motion_p95_ms=",p95(motion)," cloth_p95_ms=",p95(cloth))
	quit()
