extends "res://tests/cloth_profiles.gd"

const Aoi := preload("res://avatar/aoi.gd")
const Hero := preload("res://avatar/humanoid_traveler.gd")
const SAMPLE_COUNT := 30

func verify_skirt_contact() -> void:
	var coat := preload("res://avatar/kosode.gd").new()
	var rings := PackedVector3Array()
	for row in 9:
		for column in 24:
			var angle := TAU*column/24.
			rings.append(Vector3((.15+.02*row)*sin(angle),1.006-.0375*row,.12*cos(angle)))
	var middle := Vector3(0.,1.006-.0375*4.5,0.)
	var edge := middle+Vector3.BACK*.11
	var behind := middle+Vector3.BACK*.18
	for side in 2:
		check(is_equal_approx(coat.skirt_clearance(rings,middle,side),.278),
			"skirt clearance follows the interpolated moving side")
		check(coat.skirt_clearance(rings,edge,side)<.19 and coat.skirt_clearance(rings,behind,side)==0.,
			"skirt clearance narrows at the tangent and releases beyond the fabric")
	coat.mesh.free()
	coat.free()

# Sample the actually skinned garment below the cuff, without sampling the
# same vertices as the solver. Keep separate surfaces for both sleeves.
func lower_mesh(coat) -> Array:
	var arrays: Array = coat.mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var samples := [[],[]]
	for i in vertices.size():
		var point := vertices[i]
		if point.y>.805 or point.y<.49 or absf(point.x)<.16:
			continue
		var weight := 0.
		for k in range(i*8,i*8+8):
			var joint := indices[k]-int(coat.FIT)
			if joint>=0 and joint<2*coat.COUNT and (joint%coat.COUNT)>=coat.W*3:
				weight+=weights[k]
		if weight>=.55:
			samples[int(point.x<0.)].append(i)
	var selected := [[],[]]
	for side in 2:
		for i in mini(SAMPLE_COUNT,samples[side].size()):
			var index: int = samples[side][i*samples[side].size()/mini(SAMPLE_COUNT,samples[side].size())]
			selected[side].append([vertices[index],indices.slice(index*8,index*8+8),weights.slice(index*8,index*8+8)])
		check(selected[side].size()==SAMPLE_COUNT,"skinned lower sleeve samples in each LOD")
	return selected

func clearance(p: Vector3, side: int, coat, tube, arm: Vector3, elbow: Vector3, hand: Vector3, inv: Transform3D) -> Vector4:
	var arm_gap := minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p,arm,elbow)),
		p.distance_to(Geometry3D.get_closest_point_to_segment(p,elbow,hand)))
	var local := inv*p
	var sign_x := 1. if side==0 else -1.
	var chest: float = coat.pocket.torso_width_m*(1.-smoothstep(.13,.38,absf(local.z)))
	chest*=smoothstep(.48,.71,local.y)*(1.-smoothstep(.95,1.21,local.y))
	var skirt := 0.
	if local.y>.60 and local.y<1.05 and absf(local.z)<.4:
		var row := clampi(roundi((1.006-local.y)/.0375),0,tube.H-1)
		var edge: Vector3 = tube.pos[row*tube.W+(tube.W/4 if side==0 else 3*tube.W/4)]
		skirt = (sign_x*edge.x+.124)*(1.-smoothstep(.104,.273,absf(edge.z-local.z)))*smoothstep(.60,.70,local.y)
	return Vector4(maxf(.054-arm_gap,0.),maxf(chest-sign_x*local.x,0.),maxf(skirt-sign_x*local.x,0.),
		Aoi.push(local).length() if side==0 else 0.)

func sample(model: Hero, vertices: Array) -> Array:
	var coat = model.coat
	var inv: Transform3D = coat.frames[0].affine_inverse()
	var side_samples := []
	var meshes := Vector4.ZERO
	var proxies := Vector4.ZERO
	var finite := true
	for side in 2:
		var tag := "L" if side==0 else "R"
		var pose = model.motion.pose_space
		var arm: Vector3 = pose.get_bone_global_pose(model.motion.ids["Arm"+tag]).origin
		var elbow: Vector3 = pose.get_bone_global_pose(model.motion.ids["Elbow"+tag]).origin
		var hand: Vector3 = pose.get_bone_global_pose(model.motion.ids["Hand"+tag]).origin
		var first: int = side*coat.COUNT
		var edge: int = side*coat.W
		var seam: Vector3 = inv*((coat.pins[edge]+coat.pins[edge+coat.W-1])*.5)
		var lower := Vector3.ZERO
		var hem := Vector3.ZERO
		var bag := Vector3.ZERO
		var mesh_center := Vector3.ZERO
		for i in range(first+coat.W*2,first+coat.COUNT):
			var point: Vector3 = coat.pos[i]
			finite = finite and point.is_finite()
			lower += inv*point/(coat.W*(coat.H-2))
			if i>=first+coat.COUNT-coat.W: hem+=inv*point/coat.W
			proxies = proxies.max(clearance(point,side,coat,model.tube,arm,elbow,hand,inv))
		for i in range(side*coat.PANEL+coat.C*2,(side+1)*coat.PANEL):
			var point: Vector3 = coat.net[i]
			finite = finite and point.is_finite()
			bag+=inv*point/(coat.C*(coat.ROWS-2))
		for vertex: Array in vertices[side]:
			var point := Vector3.ZERO
			for k in 8: point += (coat.frames[vertex[1][k]]*vertex[0])*vertex[2][k]
			finite = finite and point.is_finite()
			mesh_center += inv*point/vertices[side].size()
			meshes = meshes.max(clearance(point,side,coat,model.tube,arm,elbow,hand,inv))
		side_samples.append([seam.z,lower.z,hem.z,bag.z,mesh_center.z,hem.y,absf(mesh_center.x)])
	return [side_samples,proxies,meshes,finite]

func readout(model: Hero, samples: Array, near: bool, mode: String, hz: int) -> Array:
	var directional := []
	var worst_proxies := Vector4.ZERO
	var worst_mesh := Vector4.ZERO
	var stable := true
	var settled := 0.
	var back_swing_width := Vector2.ZERO
	for i in samples.size():
		var row: Array = samples[i]
		stable = stable and row[3]
		worst_proxies = worst_proxies.max(row[1])
		worst_mesh = worst_mesh.max(row[2])
		if mode=="game" and i>=hz*5:
			for side in 2:
				settled = maxf(settled,absf(row[0][side][2]-samples[i-1][0][side][2])*hz)
		if i>=roundi(.70*hz) and i<=roundi(2.80*hz):
			for side in 2:
				if row[0][side][0]>.10:
					back_swing_width[side]=maxf(back_swing_width[side],row[0][side][6])
	for side in 2:
		var waves := []
		for field in range(1,5):
			waves.append([direction_lag(samples,side,field,1.,hz),direction_lag(samples,side,field,-1.,hz)])
		directional.append(waves)
	print("INERTIAL_WALK ",JSON.stringify({"id":model.cloth_profile.id,"mode":mode,"near":near,"hz":hz,
		"measured_frames":samples.size(),"lag_ms":directional,"proxy_mm":list4(worst_proxies*1000.),
		"mesh_mm":list4(worst_mesh*1000.),"settling_mps":settled,
		"backswing_mesh_extent_mm":[back_swing_width.x*1000.,back_swing_width.y*1000.]}))
	if "--trace-sleeve" in OS.get_cmdline_user_args():
		var trace := []
		for row in samples: trace.append(row[0])
		print("INERTIAL_TRACE ", JSON.stringify({"id":model.cloth_profile.id,"mode":mode,"near":near,"hz":hz,"points":trace}))
	check(stable and (mode!="game" or settled<.15),"finite sampled cloth and bounded stop response")
	if model.coat.inertial and mode=="game" and near and hz==60:
		# Exercise the contact change through the rendered sleeve on the island.
		# The former broad skirt envelope put this sample beyond .32 m.
		check(back_swing_width.y>.20 and back_swing_width.y<.32,
			"right lower sleeve stays close to the live pleats on backswing")
	return directional

func list4(value: Vector4) -> Array:
	return [value.x,value.y,value.z,value.w]

func direction_lag(samples: Array, side: int, field: int, direction: float, hz: int) -> float:
	var best := -INF
	var delay := 0
	for offset in range(-roundi(.10*hz),roundi(.16*hz)+1):
		var products := Vector3.ZERO
		for i in range(roundi(.70*hz),roundi(2.80*hz)):
			var seam: float = (samples[i][0][side][0]-samples[i-1][0][side][0])*hz
			if seam*direction<.08:
				continue
			var cloth: float = (samples[i+offset][0][side][field]-samples[i+offset-1][0][side][field])*hz
			products += Vector3(seam*cloth,seam*seam,cloth*cloth)
		var score := products.x/sqrt(maxf(.0001,products.y*products.z))
		if score>best:
			best = score
			delay = offset
	return delay*1000./hz

func clear_scene() -> void:
	if current_scene:
		var old := current_scene
		root.remove_child(old)
		old.queue_free()

func test_walk(entry: Dictionary, near: bool, hz: int, lab_mode: bool) -> Array:
	clear_scene()
	var samples := []
	if lab_mode:
		var lab := preload("res://motion_lab/lab.gd").new()
		lab.initial_registration = entry
		root.add_child(lab)
		current_scene = lab
		lab.stage.near_view = near
		lab.stage.update_view()
		var model: Hero = lab.stage.actor
		var vertices := lower_mesh(model.coat)
		for i in hz*4:
			await physics_frame
			samples.append(sample(model,vertices))
		return readout(model,samples,near,"lab",hz)
	else:
		var game := Game.instantiate()
		game.model.registration = entry
		root.add_child(game)
		current_scene = game
		game.set_process(false)
		game.model.update_detail(2.7 if near else 4.8)
		await frames(hz/4)
		var model: Hero = game.model
		var hud = game.controls
		var vertices := lower_mesh(model.coat)
		for i in roundi(hz*5.5):
			if i==hz/4: touch(hud.center()+Vector2.UP*48,true,1)
			if i==roundi(3.10*hz):
				touch(hud.center(),false,1)
				touch(hud.center()+Vector2.DOWN*48,true,1)
			if i==roundi(4.10*hz): touch(hud.center(),false,1)
			await physics_frame
			samples.append(sample(model,vertices))
		return readout(model,samples,near,"game",hz)

func compare_walk_direction(models: Array, near: bool, hz: int, lab_mode: bool) -> void:
	var fitted := await test_walk(models[2],near,hz,lab_mode)
	var inertial := await test_walk(models[3],near,hz,lab_mode)
	if hz==60 and not lab_mode:
		for side in 2:
			for direction in 2:
				check(inertial[side][3][direction]>fitted[side][3][direction],
					"sampled lower sleeve mesh follows its seam later in walking direction %d, side %d" % [direction,side])

func verify_wind(entry: Dictionary, double: bool, hz: int) -> void:
	var calm := await scenario(entry,double,false)
	var windy := await scenario(entry,double,true)
	var peak := Vector4.ZERO
	var path := 0.
	var settled := 0.
	var impulses := 0
	var descending := 0
	var prior := 0.
	for i in windy.size():
		var y: float = windy[i][1].y
		impulses += int(y>6.5 and y-prior>2.)
		prior = y
		path = maxf(path,windy[i][0].distance_to(calm[i][0]))
		var change: Vector4 = windy[i][2]-calm[i][2]
		if y< -2. and not windy[i][3]:
			peak = peak.max(change)
			descending += 1
		if i>=windy.size()-hz/6:
			settled = maxf(settled,change.length())
	print("INERTIAL_WIND ",JSON.stringify({"hz":hz,"double":double,"descent_samples":descending,
		"added_hem_mm":list4(peak*1000.),"settled_mm":settled*1000.,"path_mm":path*1000.,"impulses":impulses}))
	check(descending>=6 and path<.000001 and impulses==(2 if double else 1),"inertial cloth keeps the launch and landing trajectory")
	check(peak.x>.003 and maxf(peak.z,peak.w)>.006 and settled<.075,"inertial sleeve and hakama lift on descent and settle")

func run() -> void:
	verify_skirt_contact()
	var all := "--sleeve-matrix" in OS.get_cmdline_user_args()
	var models: Array = Registry.read().models
	for hz: int in ([30,60,90] if all else [60]):
		Engine.physics_ticks_per_second = hz
		for near in [false,true]:
			if all or near: await compare_walk_direction(models,near,hz,false)
			if all or not near: await compare_walk_direction(models,near,hz,true)
		await verify_wind(models[3],false,hz)
		await verify_wind(models[3],true,hz)
	quit(int(failed))
