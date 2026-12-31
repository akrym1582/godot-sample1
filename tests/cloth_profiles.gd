extends "res://tests/descent_cloth.gd"

const Profiles := preload("res://avatar/cloth/profile.gd")
const Registry := preload("res://motion_lab/model_registry.gd")
const Game := preload("res://main.tscn")

func validation() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Profiles.BASE_PATH))
	check(Profiles.error_for(source).is_empty(),"Blender profile contract accepted")
	for issue in ["schema","material","topology","pin","collider"]:
		var bad := source.duplicate(true)
		match issue:
			"schema": bad.schema = 99
			"material": bad.regions.hakama_ring.material.mass_ratio = INF
			"topology": bad.regions.sleeve_pockets.links[0][0] = 7
			"pin": bad.regions.hakama_ring.points[0][4] = 0.
			"collider": bad.colliders.left_thigh = "Jaw"
		check(not Profiles.error_for(bad).is_empty(),"reject invalid "+issue)
	var model_data := Registry.read().duplicate(true)
	model_data.models[1].id = model_data.models[0].id
	check(not Registry.error_for(model_data).is_empty(),"duplicate model ID rejected")

func scenario(entry: Dictionary, double: bool, airflow := true) -> Array:
	var old := current_scene
	if old:
		root.remove_child(old)
		old.queue_free()
	var game := Game.instantiate()
	game.model.registration = entry
	root.add_child(game)
	current_scene = game
	actor = game.model
	var hud = game.controls
	game.set_process(false)
	actor.update_detail(2.7 if double else 4.8)
	actor.tube.extra_airflow = airflow
	var rate := Engine.physics_ticks_per_second/60.
	if double:
		touch(hud.mode_button().get_center(),true,4)
		touch(hud.mode_button().get_center(),false,4)
	await frames(roundi(14*rate))
	var rows := []
	var valid: bool = actor.cloth_profile.id==entry.cloth_profile.get_file().get_basename()
	for tick in roundi(208*rate):
		if double and tick==roundi(6*rate):
			touch(hud.center()+Vector2.UP*68,true,1)
		if tick==roundi(72*rate) or (double and tick in [roundi(92*rate),roundi(103*rate)]):
			touch(hud.jump_center(),true,2)
			touch(hud.jump_center(),false,2)
		if tick==roundi(123*rate) and double:
			touch(hud.center(),false,1)
		await physics_frame
		var shape := hems()
		valid = valid and shape.is_finite() and actor.tube.pos[0].distance_to(actor.tube.rest[0])<.00001
		rows.append([game.player.position,game.player.velocity,shape,game.player.is_on_floor(),
			actor.coat.cuff_ring.hit.count(1),actor.coat.shell.collisions])
	check(valid,"registered material drives finite pinned cloth")
	return rows

func walk(entry: Dictionary, near: bool) -> Array:
	if current_scene:
		var old := current_scene
		root.remove_child(old)
		old.queue_free()
	var game := Game.instantiate()
	game.model.registration = entry
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	var model = game.model
	var coat = model.coat
	var hud = game.controls
	model.update_detail(2.7 if near else 4.8)
	await frames(15)
	var records := []
	for tick in 232:
		match tick:
			15: touch(hud.center()+Vector2.UP*48,true,1)
			125:
				touch(hud.center(),false,1)
				touch(hud.center()+Vector2.DOWN*48,true,1)
			174: touch(hud.center(),false,1)
		await physics_frame
		var sample := []
		var inverse: Transform3D = coat.frames[0].affine_inverse()
		for side in 2:
			var first: int = side*coat.COUNT
			var hem: int = first+coat.COUNT-coat.W
			var bottom: Vector3 = inverse*((coat.pos[hem]+coat.pos[hem+coat.W-1])*.5)
			var seam: Vector3 = inverse*((coat.pos[first]+coat.pos[first+coat.W-1])*.5)
			var underarm: Vector3 = inverse*coat.net[(side+1)*coat.PANEL-int(coat.C/2)-1]
			var angle := rad_to_deg(atan2(bottom.z-seam.z,seam.y-bottom.y))
			var width: float = coat.pos[hem].distance_to(coat.pos[hem+coat.W-1])
			sample.append([bottom,seam,underarm,angle,width])
		records.append([game.player.position,sample,coat.cuff_ring.hit.count(1),coat.shell.collisions])
	return records

func compare_walk(models: Array, near: bool) -> void:
	var before := await walk(models[1],near)
	var after := await walk(models[2],near)
	var peaks := Vector4.ZERO
	var settle := 0.
	var path := 0.
	var seam := 0.
	var contacts := Vector4i.ZERO
	for tick in before.size():
		path = maxf(path,before[tick][0].distance_to(after[tick][0]))
		contacts += Vector4i(before[tick][2],after[tick][2],before[tick][3],after[tick][3])
		for side in 2:
			var a: Array = before[tick][1][side]
			var b: Array = after[tick][1][side]
			seam = maxf(seam,a[1].distance_to(b[1]))
			peaks.x = maxf(peaks.x,a[0].distance_to(b[0]))
			peaks.y = maxf(peaks.y,a[2].distance_to(b[2]))
			peaks.z = maxf(peaks.z,absf(a[3]-b[3]))
			peaks.w = maxf(peaks.w,absf(a[4]-b[4]))
			if tick>=222: settle = maxf(settle,after[tick-1][1][side][0].distance_to(b[0]))
	print("SLEEVE_WALK ",JSON.stringify({"near":near,"samples":before.size(),"hem_delta_mm":1000.*peaks.x,
		"underarm_delta_mm":1000.*peaks.y,"relative_angle_delta_deg":peaks.z,"hem_width_delta_mm":1000.*peaks.w,
		"settled_motion_mm_per_frame":1000.*settle,"seam_delta_mm":1000.*seam,"path_delta_mm":1000.*path,
		"contacts":[contacts.x,contacts.y,contacts.z,contacts.w],
		"seam_to_hem_lag_frames":[lag(before,0),lag(after,0),lag(before,1),lag(after,1)]}))
	check(path<.000001 and seam<.00001 and peaks.is_finite() and peaks.x>.002 and peaks.y>.002
		and peaks.x<.10 and peaks.y<.15 and settle<.012,"sleeve study changes the hanging cloth while preserving seam and path")

func lag(samples: Array, side: int) -> int:
	# Cross-correlate sagittal hem and seam velocities during the first
	# steady stretch, leaving the reversal and stopping for separate probes.
	var best := -INF
	var delay := 0
	for offset in range(-8,17):
		var products := Vector3.ZERO
		for tick in range(45,106):
			var arm: float = samples[tick][1][side][1].z-samples[tick-1][1][side][1].z
			var hem: float = samples[tick+offset][1][side][0].z-samples[tick+offset-1][1][side][0].z
			products += Vector3(arm*hem,arm*arm,hem*hem)
		var score := products.x / sqrt(maxf(.00000001,products.y*products.z))
		if score>best:
			best = score
			delay = offset
	return delay

func run() -> void:
	validation()
	var models: Array = Registry.read().models
	for double in [false,true]:
		var a := await scenario(models[0],double)
		var b := await scenario(models[1],double)
		var path := 0.
		var differences := Vector4.ZERO
		var settled := 0.
		var observed := 0
		var contacts := Vector4i.ZERO
		var impulses := 0
		var prior_vertical := 0.
		for i in a.size():
			path = maxf(path,a[i][0].distance_to(b[i][0]))
			var delta: Vector4 = b[i][2]-a[i][2]
			var vertical: float = b[i][1].y
			impulses += int(vertical>6.5 and vertical-prior_vertical>2.)
			prior_vertical = vertical
			if not b[i][3] and vertical< -2.:
				observed += 1
				for j in 4:
					differences[j] = maxf(differences[j],absf(delta[j]))
				contacts += Vector4i(a[i][4],b[i][4],a[i][5],b[i][5])
			if i>=198:
				settled = maxf(settled,delta.length())
		print("CLOTH_PROFILE ",JSON.stringify({"double":double,"near":double,
			"descent_samples":observed,"path_delta_mm":1000.*path,
			"hem_delta_mm":[differences.x*1000.,differences.y*1000.,differences.z*1000.,differences.w*1000.],
			"settled_delta_mm":1000.*settled,"contact_samples":[contacts.x,contacts.y,contacts.z,contacts.w]}))
		check(path<.000001 and impulses==(2 if double else 1) and observed>=10,
			"swapping cloth material leaves jump input and trajectory intact")
		check(differences.x>.002 and maxf(differences.z,differences.w)>.003
			and differences.length()<.25 and settled<.035,"Blender material changes descent and settles")
	for near in [false,true]:
		await compare_walk(models,near)
	quit(int(failed))
