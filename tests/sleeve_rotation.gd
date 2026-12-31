extends "res://tests/sleeve_hold.gd"

const Cuff := preload("res://avatar/cuff.gd")
const CASES := ["time control","hand roll","hand bend","forearm roll","auxiliary twist"]

func samples(coat: Coat, side: int) -> Array:
	var arrays := coat.mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var result := [[],[],[]]
	var count := [0,0,0]
	var cuff_axis: Vector3 = (Cuff.ELBOW[side]-Cuff.WRIST[side]).normalized()
	for i in vertices.size():
		var p := vertices[i]
		if int(p.x<0.)!=side or absf(p.x)<.163 or p.y<.57 or p.y>1.14:
			continue
		var to_cuff: Vector3 = p-Cuff.WRIST[side]
		var chart := coat.coordinate(p)
		var group := -1
		if absf(to_cuff.dot(cuff_axis))<.045 and to_cuff.slide(cuff_axis).length()<.112:
			group=0
		elif chart.z>.22 and chart.y>1.25 and p.y>.805:
			group=1
		elif chart.z>.75 and chart.y>2.30 and p.y<.835:
			group=2
		if group<0:
			continue
		var first := i*8
		var share := 0.
		for k in range(first,first+8):
			if joints[k]>=Coat.FIT and joints[k]<Coat.FIT+Coat.COUNT*2:
				share+=weights[k]
		var arm := 0.
		for k in range(first,first+8):
			if joints[k] in Cuff.PANELS[side] or (joints[k]>=Cuff.START and joints[k]<Cuff.CREST+4*Cuff.BANDS):
				arm+=weights[k]
		if count[group]%4==0:
			result[group].append([p,joints.slice(first,first+8),weights.slice(first,first+8),share,arm])
		count[group]+=1
	return result

func read_vertex(p: Vector3, joints: PackedInt32Array, weights: PackedFloat32Array, i: int) -> Array:
	return [p,joints.slice(i*8,i*8+8),weights.slice(i*8,i*8+8)]

func skin_vertex(row: Array, coat: Coat) -> Vector3:
	var point := Vector3.ZERO
	for i in 8:
		point+=(coat.frames[row[1][i]]*row[0])*row[2][i]
	return point

func sample_points(groups: Array, coat: Coat) -> Array:
	var result := [[],[],[]]
	for region in 3:
		for row: Array in groups[region]:
			result[region].append(skin_vertex(row,coat))
	return result

func mesh_triangles(coat: Coat, side: int) -> Array:
	var arrays := coat.mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var selected := PackedByteArray()
	selected.resize(points.size())
	for i in points.size():
		var p := points[i]
		if int(p.x<0.)==side and absf(p.x)>.163 and p.y>.70 and p.y<.98 and coat.coordinate(p).z>.28:
			selected[i]=1
	var triangles := []
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		if selected[a] and selected[b] and selected[c]:
			triangles.append([a,b,c])
	var group := []
	var count := mini(150,triangles.size())
	for i in count:
		var samples := []
		for index: int in triangles[i*triangles.size()/count]:
			samples.append(read_vertex(points[index],bones,weights,index))
		group.append(samples)
	return group

func sample_triangles(triangles: Array, coat: Coat) -> Array:
	var result := []
	for triangle: Array in triangles:
		result.append([skin_vertex(triangle[0],coat),skin_vertex(triangle[1],coat),skin_vertex(triangle[2],coat)])
	return result

func sweep_pose(stage, side: int, which: String, amount: float) -> Array:
	stage.sample_joints()
	var actor = stage.actor
	var pose = actor.motion.pose_space
	var tag := "L" if side==0 else "R"
	var hand_id: int = actor.motion.ids["Hand"+tag]
	var elbow_id: int = actor.motion.ids["Elbow"+tag]
	var id := hand_id
	var hand: Transform3D = pose.get_bone_global_pose(hand_id)
	var elbow: Vector3 = pose.get_bone_global_pose(elbow_id).origin
	var axis := hand.basis.y
	var angle := 0. if which=="time control" else 57.
	match which:
		"hand bend":
			axis=hand.basis.x
			angle=45.
		"forearm roll":
			id=elbow_id
			axis=(hand.origin-elbow).normalized()
		"auxiliary twist":
			id=actor.motion.ids["Drape"+tag]
			axis=(hand.origin-elbow).normalized()
			angle=40.
	if amount!=0.:
		var global: Transform3D = actor.rig.get_bone_global_pose(id)
		global.basis=Basis(axis.normalized(),deg_to_rad(angle)*amount)*global.basis
		actor.rig.set_bone_global_pose(id,global)
		actor.rig.force_update_all_bone_transforms()
	var turned: Transform3D = pose.get_bone_global_pose(hand_id)
	return [turned.origin,turned.origin-turned.basis.y*.168,elbow,turned.origin.distance_to(hand.origin)]

func advance(stage, side: int, motion: String, amount: float, dt: float) -> Array:
	var hand := sweep_pose(stage,side,motion,amount)
	var actor = stage.actor
	actor.tube.step(actor.motion,dt)
	actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,dt)
	return hand

func quantile(values: Array, fraction: float) -> float:
	if values.is_empty():
		return 0.
	var ordered := values.duplicate()
	ordered.sort()
	return ordered[roundi(fraction*(ordered.size()-1))]

func contact_gap(point: Vector3, hand: Array) -> float:
	var wrist: Vector3 = hand[0]
	return minf(point.distance_to(Geometry3D.get_closest_point_to_segment(point,wrist,hand[1])),
		point.distance_to(Geometry3D.get_closest_point_to_segment(point,wrist,hand[2])))

func surface_error(start: Array, finish: Array, before_hand: Array, after_hand: Array) -> Array:
	var angles := []
	var strain := []
	for i in start.size():
		var a: Array = start[i]
		var b: Array = finish[i]
		var touches := false
		for k in 3:
			touches = touches or contact_gap(a[k],before_hand)<.106 or contact_gap(b[k],after_hand)<.106
		if touches:
			continue
		var first: Vector3 = (a[1]-a[0]).cross(a[2]-a[0])
		var second: Vector3 = (b[1]-b[0]).cross(b[2]-b[0])
		if first.length_squared()>1e-12 and second.length_squared()>1e-12:
			angles.append(rad_to_deg(first.angle_to(second)))
		for k in 3:
			var next := (k+1)%3
			var initial: float = a[k].distance_to(a[next])
			if initial>.001:
				strain.append(100.*absf(b[k].distance_to(b[next])/initial-1.))
	return [angles.size(),quantile(angles,.95),quantile(strain,.95)]

func compare(stage, side: int, mode: String, groups: Array, triangles: Array, hz: int) -> void:
	var coat: Coat = stage.actor.coat
	var dt := 1./hz
	coat.pos.clear()
	stage.actor.tube.pos.clear()
	var before_hand := []
	for i in roundi(1.35*hz):
		before_hand=advance(stage,side,mode,0.,dt)
	var start := sample_points(groups,coat)
	var original := coat.pos.duplicate()
	var initial_triangles := sample_triangles(triangles,coat)
	for until in 2:
		var updated_hand := []
		for i in (1 if until==0 else roundi(.42*hz)):
			updated_hand=advance(stage,side,mode,1.,dt)
		var now := sample_points(groups,coat)
		var report := []
		for area in 3:
			var all := []
			var free := []
			var dz := []
			var dy := []
			var arm_share := 0.
			var sim_share := 0.
			for i in groups[area].size():
				var v: Vector3 = now[area][i]-start[area][i]
				all.append(v.length())
				arm_share+=groups[area][i][4]
				sim_share+=groups[area][i][3]
				if contact_gap(start[area][i],before_hand)>.106 and contact_gap(now[area][i],updated_hand)>.106:
					free.append(v.length())
					dy.append(absf(v.y))
					dz.append(absf(v.z))
			var count: int = groups[area].size()
			report.append({"count":count,"noncontact":free.size(),"p95_mm":1000.*quantile(all,.95),
				"noncontact_p95_mm":1000.*quantile(free,.95),"noncontact_z_mm":1000.*quantile(dz,.95),
				"noncontact_y_mm":1000.*quantile(dy,.95),"sim_share":sim_share/maxi(1,count),
				"arm_share":arm_share/maxi(1,count)})
		var net := []
		for i in range(side*Coat.COUNT,(side+1)*Coat.COUNT):
			net.append(original[i].distance_to(coat.pos[i]))
		print("TWIST ",JSON.stringify({"side":side,"case":mode,"late":until==1,"hz":hz,"near":stage.near_view,
			"hand_error_mm":updated_hand[3]*1000.,"net95_mm":quantile(net,.95)*1000.,"regions":report,
			"surface":surface_error(initial_triangles,sample_triangles(triangles,coat),before_hand,updated_hand)}))

func run() -> void:
	var argv := OS.get_cmdline_user_args()
	if argv.size()<3:
		push_error("Usage: -- <30|60|90> <model index> <near|far>")
		quit(1)
		return
	var hz := int(argv[0])
	var index := int(argv[1])
	var models: Array = Registry.read().models
	if hz not in [30,60,90] or index<0 or index>=models.size() or argv[2] not in ["near","far"]:
		push_error("Expected a supported rate, model index and LOD")
		quit(1)
		return
	var lab := Lab.new()
	lab.initial_registration=models[index]
	root.add_child(lab)
	current_scene=lab
	var stage = lab.stage
	stage.set_physics_process(false)
	stage.near_view=argv[2]=="near"
	stage.update_view()
	var pose = stage.actor.motion.pose_space
	await frames(4)
	for side in 2:
		var tag := "L" if side==0 else "R"
		var rear := -INF
		var phase := 0.
		for i in 90:
			stage.clock=stage.clip.length*i/90.
			stage.sample_joints()
			var wrist: Vector3 = pose.get_bone_global_pose(stage.actor.motion.ids["Hand"+tag]).origin
			var shoulder: Vector3 = pose.get_bone_global_pose(stage.actor.motion.ids["Arm"+tag]).origin
			if shoulder.z-wrist.z>rear:
				phase=stage.clock
				rear=shoulder.z-wrist.z
		stage.clock=phase
		var coat: Coat = stage.actor.coat
		var candidate := coat.free_sleeve
		# Sample the same rest-space vertices in both profiles. The actual
		# skin has already been generated with the selected profile.
		coat.free_sleeve=false
		var selected := samples(coat,side)
		var triangles := mesh_triangles(coat,side)
		coat.free_sleeve=candidate
		for trial in CASES:
			compare(stage,side,trial,selected,triangles,hz)
	quit()
