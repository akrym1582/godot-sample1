extends "res://tests/underarm_probe.gd"

func pick(coat: Coat) -> Array:
	var mesh = coat.mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = mesh[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh[Mesh.ARRAY_WEIGHTS]
	var faces: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
	# Keep exactly the original sample IDs even when the rest cut changes.
	var reference := points
	if coat.continuous and coat.continuous.cut_study:
		reference=coat.continuous.source_vertices["near" if points.size()==44793 else "far"]
	var regions := PackedByteArray()
	regions.resize(points.size())
	for i in points.size():
		var is_underarm := 0.
		for k in range(i*8,i*8+8):
			if ids[k]>=Coat.GUSSET and ids[k]<Coat.GUSSET+Coat.SUPPORT.size()*3*Coat.C:
				is_underarm+=weights[k]
		if coat.coordinate(reference[i]).z>.73 and reference[i].y<.88:
			regions[i]=1
		elif is_underarm>.25 and points[i].y>.9 and points[i].y<1.25:
			regions[i]=2
	var edges := [{},{},{}]
	var family := [[],[],[]]
	for i in range(0,faces.size(),3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		var group := regions[a]
		for edge in [[a,b,c],[b,c,a],[c,a,b]]:
			if group!=0 and regions[b]==group and regions[c]==group:
				add_edge(edge,edges[group-1],family[group-1])
			if seam_edge(coat,reference[edge[0]],reference[edge[1]]):
				add_edge(edge,edges[2],family[2])
	var selected := [[],[],[]]
	for g in 3:
		for j in mini(family[g].size(),256):
			var pack := []
			for k: int in family[g][j*family[g].size()/mini(family[g].size(),256)]:
				pack.append([points[k],ids.slice(8*k,8*k+8),weights.slice(8*k,8*k+8)])
			selected[g].append(pack)
	return selected

# Pick this strip in rest space. Changing the skin weights must not move
# the measured edges from one region to another.
func seam_edge(coat: Coat, a: Vector3, b: Vector3) -> bool:
	if minf(a.y,b.y)<.68 or maxf(a.y,b.y)>=1.03 or minf(absf(a.x),absf(b.x))<.133 or a.x*b.x<=0.:
		return false
	var blend_a := coat.coordinate(a).z
	var blend_b := coat.coordinate(b).z
	return maxf(blend_a,blend_b)>=.10 and minf(blend_a,blend_b)<=.75

func add_edge(edge: Array, seen: Dictionary, target: Array) -> void:
	var key := Vector2i(mini(edge[0],edge[1]),maxi(edge[0],edge[1]))
	if seen.has(key):
		target.append([key.x,key.y,seen[key],edge[2]])
	else:
		seen[key]=edge[2]

func bend(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> float:
	var u := (b-a).cross(c-a)
	var v := (d-a).cross(b-a)
	return rad_to_deg(u.angle_to(v)) if minf(u.length_squared(),v.length_squared())>1e-14 else -1.

func pull(sample: Array, coat: Coat) -> Vector3:
	var result := Vector3.ZERO
	for i in 8:
		result+=(coat.frames[sample[1][i]]*sample[0])*sample[2][i]
	return result

func readout(coat: Coat, selected: Array) -> Array:
	var net_shape := []
	for b in 2:
		for row in range(1,Coat.H-1):
			for col in range(Coat.W-1):
				var i := b*Coat.COUNT+row*Coat.W+col
				var j := i+1
				var k := i+Coat.W
				var l := k+1
				var pa := coat.pos[i]
				var pb := coat.pos[j]
				var pc := coat.pos[k]
				var pd := coat.pos[l]
				var a0 := (pa-pb).cross(pc-pb).length()
				var a1 := (pd-pb).cross(pc-pb).length()
				var r0 := (coat.rest[i]-coat.rest[j]).cross(coat.rest[k]-coat.rest[j]).length()
				var r1 := (coat.rest[l]-coat.rest[j]).cross(coat.rest[k]-coat.rest[j]).length()
				var min_area := minf(a0/r0,a1/r1)
				var fold := bend(pb,pc,pa,pd) if min_area>=.04 else -1.
				var shear := absf(rad_to_deg((pb-pa).angle_to(pc-pa))-rad_to_deg((coat.rest[j]-coat.rest[i]).angle_to(coat.rest[k]-coat.rest[i])))
				net_shape.append([(a0+a1)/(r0+r1),fold,shear,(pb-pa).length()/coat.rest[i].distance_to(coat.rest[j]),
					(pc-pa).length()/coat.rest[i].distance_to(coat.rest[k]),min_area])
	var rendered := [[],[],[]]
	for g in selected.size():
		for edge: Array in selected[g]:
			var a := pull(edge[0],coat)
			var b := pull(edge[1],coat)
			var c := pull(edge[2],coat)
			var d := pull(edge[3],coat)
			var base := bend(edge[0][0],edge[1][0],edge[2][0],edge[3][0])
			var old_a: float = (edge[1][0]-edge[0][0]).cross(edge[2][0]-edge[0][0]).length()
			var old_b: float = (edge[1][0]-edge[0][0]).cross(edge[3][0]-edge[0][0]).length()
			if minf(old_a,old_b)>1e-10:
				var min_area := minf((b-a).cross(c-a).length()/old_a,(b-a).cross(d-a).length()/old_b)
				var fold := bend(a,b,c,d) if min_area>=.04 else -1.
				var rest_edge: Vector3 = edge[1][0]-edge[0][0]
				rendered[g].append([fold,base,min_area,b.distance_to(a)/rest_edge.length(),
					absf(rest_edge.normalized().y),rest_edge.length()])
	return [net_shape,rendered]

func pocket_positions(coat: Coat) -> Array:
	var values := []
	var local := coat.frames[0].affine_inverse()
	for point in coat.pos:
		var p := local*point
		values.append([p.x,p.y,p.z])
	return values

func lining_pairs(coat: Coat, near: bool) -> Array:
	var samples := []
	if not coat.continuous: return samples
	var data: Array = coat.mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
	var bindings: Array = coat.continuous.binding["near" if near else "far"]
	var valid := true
	for i in 96:
		var row: Array = bindings[i*bindings.size()/96]
		var a := int(row[0])
		var b := int(row[1])
		var a_joints := joints.slice(a*8,a*8+8)
		var a_weights := weights.slice(a*8,a*8+8)
		valid = valid and a_joints==joints.slice(b*8,b*8+8) and a_weights==weights.slice(b*8,b*8+8)
		samples.append([[points[a],a_joints,a_weights],[points[b],a_joints,a_weights]])
	check(valid,"the shell and lining share the same surface weights")
	return samples

func measure_thickness(coat: Coat, pairs: Array) -> Array:
	var lengths := []
	for pair in pairs:
		lengths.append([pair[0][0].distance_to(pair[1][0]),pull(pair[0],coat).distance_to(pull(pair[1],coat))])
	return lengths

func surface_positions(coat: Coat) -> Array:
	var points := []
	if coat.continuous:
		var local := coat.frames[0].affine_inverse()
		for p: Vector3 in coat.continuous.pos:
			var point := local*p
			points.append([point.x,point.y,point.z])
	return points

func cuff_gaps(coat: Coat) -> Array:
	var gaps := []
	for side in 2:
		var target := coat.pins[(side+1)*Coat.W-1]
		var offset := side*Coat.COUNT+Coat.W-1
		gaps.append(coat.pos[offset].distance_to(target))
	return gaps

func check_intrinsic(study) -> void:
	var points: PackedVector3Array = study.material_points
	var areas: PackedFloat32Array = study.material_area
	var triangles: PackedInt32Array = study.triangles
	var valid := points.size()==(330 if OS.get_cmdline_user_args().has("--local-folds") else 250) and areas.size()*3==triangles.size()
	if valid:
		for i in areas.size():
			var a := points[triangles[3*i]]
			var b := points[triangles[3*i+1]]
			var c := points[triangles[3*i+2]]
			valid=valid and areas[i]>0. and absf((b-a).cross(c-a).length()*.5-areas[i])<1e-7
		for links in study.steps_by_side:
			for edge: Vector3 in links:
				valid=valid and absf(points[int(edge.x)].distance_to(points[int(edge.y)])-edge.z)<1e-6
		for crown in study.opening_nodes:
			for i in crown:
				for j in crown:
					var spacing: float = study.material_rim[i].distance_to(study.material_rim[j])
					valid=valid and absf(points[i].distance_to(points[j])-spacing)<1e-6
	check(valid,"spread areas, structural lengths and supported cuff spacing match")

# Same far draw pair as the cut comparison, including both incident faces.
# Its actual units are independent of the solver's chosen rest lengths.
func report_cuff(coat: Coat, e: Array, tick: int) -> void:
	var a := pull(e[0],coat)
	var b := pull(e[1],coat)
	var c := pull(e[2],coat)
	var d := pull(e[3],coat)
	print("CUFF_MM_MM2 ",tick," ",1000.*a.distance_to(b)," ",
		(b-a).cross(c-a).length()*500000.," ",(b-a).cross(d-a).length()*500000.)

# Optional raw samples in the paired Blender binding order. Both faces
# use the actual rendered joints and weights, including far decimation.
func sample_surface(coat: Coat, near: bool, out: FileAccess) -> void:
	var mesh := coat.mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = mesh[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh[Mesh.ARRAY_WEIGHTS]
	var sample := PackedVector3Array()
	for record in coat.continuous.binding["near" if near else "far"]:
		for j in 2:
			var vertex := int(record[j])
			var result := Vector3.ZERO
			for i in range(8*vertex,8*vertex+8):
				if weights[i]>0.: result+=(coat.frames[ids[i]]*points[vertex])*weights[i]
			sample.append(result)
	out.store_buffer(sample.to_byte_array())

func run() -> void:
	var argv := OS.get_cmdline_user_args()
	if argv.size()<4:
		push_error("Usage: -- <30|60|90> <near|far> <registration index> <trace.jsonl> [--sleeve-material-study|--sleeve-seam-study|--continuous-sleeve-study]")
		quit(1)
		return
	var hz := int(argv[0])
	var near := argv[1]=="near"
	var index := int(argv[2])
	var models: Array = Registry.read().get("models",[])
	if hz not in [30,60,90] or argv[1] not in ["near","far"] or index<0 or index>=models.size():
		push_error("Expected a supported rate, LOD and registration")
		quit(1)
		return
	Engine.physics_ticks_per_second=hz
	var game = start_game(models[index],near)
	await frames(hz/3)
	var coat: Coat = game.model.coat
	var hud = game.controls
	var selected := pick(coat)
	var wants_study := argv.has("--sleeve-material-study") or argv.has("--sleeve-seam-study")
	check(coat.material_study==wants_study,"selected sleeve study is active on the island")
	var continuous := argv.has("--continuous-sleeve-study")
	check((coat.continuous!=null)==continuous,"continuous material surface follows the selected debug mode")
	if continuous:
		check(coat.continuous.rest.size()==(330 if argv.has("--local-folds") else 250),"uses the authored local proxy")
		if argv.has("--sleeve-cut-study"):
			var study = coat.continuous
			check(study.cut_study,"loaded the spread cut")
			check(study.intrinsic==argv.has("--intrinsic-study"),"correct sleeve material mode")
			if study.intrinsic: check_intrinsic(study)
			check(study.local_folds==argv.has("--local-folds"),"selected the requested physical resolution")
			if study.local_folds and (argv.has("--ring-sleeves") or argv.has("--pocket-sleeves")):
				check(study.triangles.size()==(600 if argv.has("--pocket-sleeves") else 612)*3,"two continuous ring panels")
				for side in 2:
					var span: Vector2i = study.active_range[side]
					var fixed := 0
					for i in range(span.x,span.y):
						if study.inverse_mass[i]==0.0: fixed+=1
					check(span.y-span.x==165 and fixed==15-2*side,"ring supports and free nodes")
			elif study.local_folds:
				var valid: bool = study.triangles.size()==585*3
				for span: Vector2i in study.active_range:
					valid=valid and span.y-span.x==165
					for i in range(span.x+125,span.y):
						valid=valid and study.inverse_mass[i]>0. and study.pin_sites[i]<0 and not study.cuff_sites[i]
				check(valid,"all eighty added sites are free physical samples")
			for side in 2:
				var nodes: PackedInt32Array = study.opening_nodes[side]
				check(nodes.size()==[6,5][side],"upper opening support count for side %d" % side)
				for node in nodes:
					check(study.cuff_sites[node] and study.inverse_mass[node]==0. and study.pin_sites[node]<0,"upper cuff actually supported")
		if argv.has("--sleeve-opening-study"):
			check(coat.continuous.opening_boundary,"selected the sliding opening trial")
			var valid_opening := true
			for nodes in coat.continuous.opening_nodes:
				valid_opening=valid_opening and not nodes.is_empty()
				for site in nodes:
					valid_opening=valid_opening and coat.continuous.cuff_sites[site]!=0 and coat.continuous.pin_sites[site]<0
			check(valid_opening,"only the authored opening receives the sliding support")
		for i in coat.continuous.pin_sites.size():
			if coat.continuous.pin_sites[i]>=0:
				check(not coat.continuous.source_joints[i].is_empty(),"found native weights for the sewn point")
	check(not selected[0].is_empty() and not selected[2].is_empty(),"sampled the sleeve panel and its fitted transition")
	if failed:
		quit(1)
		return
	var pairs := lining_pairs(coat,near)
	var output := FileAccess.open(argv[3],FileAccess.WRITE)
	if not output:
		push_error("Cannot write the sleeve fabric trace")
		quit(1)
		return
	output.store_line(JSON.stringify({"counts":[selected[0].size(),selected[1].size(),selected[2].size()],"hz":hz,"near":near,
		"regions":["lower_panel","underarm","fitted_transition"],"material_study":coat.material_study,"seam_study":coat.seam_study,"continuous":continuous,
		"excluded_fold":"-1 means a constituent triangle is degenerate or below 4 percent of its rest area"}))
	var center: Vector2 = hud.center()
	var maximum_stretch := 0.
	var top_speed := 0.
	var raw: FileAccess
	if hz==60 and continuous and argv.has("--paired-trace"):
		raw=FileAccess.open(argv[3]+".pairs",FileAccess.WRITE)
		check(raw!=null,"can store the native sleeve trace")
	if argv.has("--strain-rates"):
		check(continuous and coat.continuous.strain_rates,"selected strain-rate damping on the island")
	var continuous_peak := 0.
	if not hud.automatic:
		var mode: Vector2 = hud.mode_button().get_center()
		touch(mode,true,4)
		touch(mode,false,4)
	for tick in hz*7:
		var t := float(tick)/hz
		if tick==roundi(.25*hz): touch(center+Vector2.UP*42,true,1)
		if tick==roundi(1.70*hz):
			drag(center+Vector2.UP*68,1)
		if tick==roundi(3.8*hz): drag(center+Vector2.DOWN*68,1)
		if tick in [roundi(4.17*hz),roundi(4.48*hz),roundi(4.64*hz)]:
			touch(hud.jump_center(),true,2)
			touch(hud.jump_center(),false,2)
		if tick==roundi(5.18*hz): touch(center,false,1)
		await physics_frame
		var velocity: Vector3 = game.player.velocity
		top_speed=maxf(top_speed,Vector2(velocity.x,velocity.z).length())
		if coat.shaped_sleeve:
			for edge: Vector4 in coat.links:
				var a := int(edge.x)
				var b := int(edge.y)
				if absi(a%Coat.W-b%Coat.W)+absi(a/Coat.W-b/Coat.W)==1:
					maximum_stretch=maxf(maximum_stretch,coat.pos[a].distance_to(coat.pos[b])/edge.z)
		if continuous:
			for links in coat.continuous.steps_by_side:
				for link: Vector3 in links:
					var length := coat.continuous.pos[int(link.x)].distance_to(coat.continuous.pos[int(link.y)])
					continuous_peak=maxf(continuous_peak,length/link.z)
		if raw and tick in [0,14,77,156,227,228,229,233,254,255,256,257,316,380,419]:
			sample_surface(coat,near,raw)
		if hz==60 and not near and argv.has("--sleeve-cut-study") and tick in [0,14,77,156,228,233,254,255,256,316,380,419]:
			report_cuff(coat,selected[2][181],tick)
		if tick%maxi(1,hz/30)==0:
			output.store_line(JSON.stringify([t,game.player.velocity.length(),game.model.motion.state,
				readout(coat,selected),pocket_positions(coat),cuff_gaps(coat),surface_positions(coat),coat.continuous.step_usec if continuous else 0,measure_thickness(coat,pairs)]))
	check(top_speed>10.,"trace reached the 11 m/s dash (peak %.2f m/s)"%top_speed)
	if continuous:
		check(is_finite(continuous_peak) and continuous_peak<3.0,"continuous constraints retain finite cloth (peak %.2f)"%continuous_peak)
	if coat.shaped_sleeve:
		var limit := 1.36 if coat.material_study else 3.
		check(maximum_stretch<limit,"pocket grid remains bounded through sprint, reversal and jump (peak %.2f)"%maximum_stretch)
	quit(int(failed))
