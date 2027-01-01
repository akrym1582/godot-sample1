extends "res://tests/rig.gd"

const ContinuousSleeve = preload("res://avatar/sleeve_surface.gd")

func hems() -> Vector4:
	var tube = actor.tube
	var coat = actor.coat
	var top: Vector3 = coat.prev.basis.inverse()*Vector3.UP
	var lateral := Vector2(INF,-INF)
	var rise := 0.
	for i in range(tube.N-tube.W,tube.N):
		var p: Vector3 = tube.pos[i]
		lateral = Vector2(minf(lateral.x,p.x),maxf(lateral.y,p.x))
		rise += (p-tube.rest[i]).dot(tube.up)
	var sleeve := Vector2.ZERO
	if coat.continuous:
		var surface: ContinuousSleeve = coat.continuous
		for side in 2:
			var panel := surface.active_range[side]
			var hem := 0.
			var seam := 0.
			var hem_count := 0
			var seam_count := 0
			for i in range(panel.x,panel.y):
				if surface.rest[i].y<.68:
					hem+=surface.pos[i].dot(top)
					hem_count+=1
				if surface.pin_sites[i]>=0:
					seam+=surface.pos[i].dot(top)
					seam_count+=1
			sleeve[side]=hem/maxi(1,hem_count)-seam/maxi(1,seam_count)
	else:
		for side in 2:
			for col in coat.W:
				var pin: int = side*coat.COUNT+col
				var hem: Vector3 = coat.pos[pin+coat.COUNT-coat.W]-coat.pos[pin]
				sleeve[side] += hem.dot(top)/coat.W
	return Vector4(rise/tube.W,lateral.y-lateral.x,sleeve.x,sleeve.y)

func take(enhanced: bool, sprint: bool) -> Array:
	if "--rounded" in OS.get_cmdline_user_args():
		var scene := preload("res://main.tscn").instantiate()
		for entry: Dictionary in preload("res://motion_lab/model_registry.gd").read().models:
			if entry.id=="traveler-woven-shaped":
				scene.model.registration=entry
				break
		change_scene_to_node(scene)
	else:
		change_scene_to_file("res://main.tscn")
	await scene_changed
	actor = current_scene.model
	if "--rounded" in OS.get_cmdline_user_args():
		check(actor.coat.shaped_sleeve,"rounded sleeve uses the registered solver on the island")
	if "--continuous-sleeve-study" in OS.get_cmdline_user_args():
		check(actor.coat.continuous!=null,"descent probe measures the continuous material")
	var game := current_scene
	var hud = game.controls
	game.set_process(false)
	actor.update_detail(2.7 if sprint else 4.8)
	actor.tube.extra_airflow = enhanced
	if sprint:
		var toggle: Vector2 = hud.mode_button().get_center()
		touch(toggle,true,4)
		touch(toggle,false,4)
	await frames(14)
	var samples := []
	var valid := true
	for tick in 208:
		if tick==6 and sprint:
			touch(hud.center()+Vector2.UP*68,true,1)
		if tick==72 or (sprint and tick in [92,103]):
			touch(hud.jump_center(),true,2)
			touch(hud.jump_center(),false,2)
		if tick==123 and sprint:
			touch(hud.center(),false,1)
		await physics_frame
		var state := hems()
		var error := 0.
		for pin in actor.tube.W:
			error = maxf(error,actor.tube.pos[pin].distance_to(actor.tube.rest[pin]))
		valid = valid and state.is_finite() and error<.00001
		samples.append([game.player.position,game.player.velocity,state,game.player.is_on_floor()])
	check(valid,"finite hems and fixed waistband")
	return samples

func run() -> void:
	for sprint in [false,true]:
		var base := await take(false,sprint)
		var trial := await take(true,sprint)
		var peak := Vector4.ZERO
		var descent := 0
		var grounded := 0
		var ended := 0.
		var maximum_path_error := 0.
		var ground_delta := 0.
		for tick in trial.size():
			var p: Vector3 = trial[tick][0]
			var v: Vector3 = trial[tick][1]
			var values: Vector4 = trial[tick][2]
			var gap: Vector4 = values-base[tick][2]
			maximum_path_error = maxf(maximum_path_error,p.distance_to(base[tick][0]))
			if not trial[tick][3] and v.y < -2.:
				for metric in 4:
					peak[metric] = maxf(peak[metric],gap[metric])
				descent += 1
			if trial[tick][3] and tick<72:
				grounded += 1
				ground_delta = maxf(ground_delta,gap.length())
			if tick>=198: ended = maxf(ended,gap.length())
		print("DESCENT ",JSON.stringify({"double":sprint,"near":sprint,"aerial_samples":descent,
			"grounded_baseline_samples":grounded,"peak_added_mm":[peak.x*1000.,peak.y*1000.,peak.z*1000.,peak.w*1000.],
			"settled_delta_mm":ended*1000.,"prior_ground_delta_mm":ground_delta*1000.,
			"max_trajectory_delta_mm":maximum_path_error*1000.}))
		check(maximum_path_error<.000001 and ground_delta<.001 and descent>=10,
			"fall airflow leaves capsule trajectory and ordinary ground movement intact")
		check(peak.x>.004 and peak.y>.006 and maxf(peak.z,peak.w)>.008 and peak.length()<.26 and ended<.014,
			"free sleeve and hakama hems open on descent and settle")
	quit(int(failed))
