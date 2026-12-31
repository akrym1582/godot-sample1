extends "res://tests/underarm_probe.gd"

func pick(coat: Coat) -> Array:
	var mesh = coat.mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = mesh[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh[Mesh.ARRAY_WEIGHTS]
	var faces: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
	var regions := PackedByteArray()
	regions.resize(points.size())
	for i in points.size():
		var is_panel := 0.
		var is_underarm := 0.
		for k in range(i*8,i*8+8):
			if ids[k]>=Coat.FIT and ids[k]<Coat.FIT+Coat.COUNT*2:
				is_panel+=weights[k]
			if ids[k]>=Coat.GUSSET and ids[k]<Coat.GUSSET+Coat.SUPPORT.size()*3*Coat.C:
				is_underarm+=weights[k]
		if is_panel>.7 and points[i].y<.88:
			regions[i]=1
		elif is_underarm>.25 and points[i].y>.9 and points[i].y<1.25:
			regions[i]=2
	var edges := {}
	var family := [[],[]]
	for i in range(0,faces.size(),3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		var group := regions[a]
		if group==0 or regions[b]!=group or regions[c]!=group:
			continue
		for edge in [[a,b,c],[b,c,a],[c,a,b]]:
			var low: int = mini(edge[0],edge[1])
			var high: int = maxi(edge[0],edge[1])
			var key := Vector2i(low,high)
			if edges.has(key):
				var feature := [low,high,edges[key],edge[2]]
				family[group-1].append(feature)
			else:
				edges[key]=edge[2]
	var selected := [[],[]]
	for g in 2:
		for j in mini(family[g].size(),256):
			var pack := []
			for k: int in family[g][j*family[g].size()/mini(family[g].size(),256)]:
				pack.append([points[k],ids.slice(8*k,8*k+8),weights.slice(8*k,8*k+8)])
			selected[g].append(pack)
	return selected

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
	var rendered := [[],[]]
	for g in 2:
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

func run() -> void:
	var argv := OS.get_cmdline_user_args()
	if argv.size()!=4:
		push_error("Usage: -- <30|60|90> <near|far> <registration index> <trace.jsonl>")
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
	var output := FileAccess.open(argv[3],FileAccess.WRITE)
	if not output:
		push_error("Cannot write the sleeve fabric trace")
		quit(1)
		return
	output.store_line(JSON.stringify({"counts":[selected[0].size(),selected[1].size()],"hz":hz,"near":near,
		"excluded_fold":"-1 means a constituent triangle is degenerate or below 4 percent of its rest area"}))
	var center: Vector2 = hud.center()
	var maximum_stretch := 0.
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
		if coat.shaped_sleeve:
			for edge: Vector4 in coat.links:
				var a := int(edge.x)
				var b := int(edge.y)
				if absi(a%Coat.W-b%Coat.W)+absi(a/Coat.W-b/Coat.W)==1:
					maximum_stretch=maxf(maximum_stretch,coat.pos[a].distance_to(coat.pos[b])/edge.z)
		if tick%maxi(1,hz/30)==0:
			output.store_line(JSON.stringify([t,game.player.velocity.length(),game.model.motion.state,
				readout(coat,selected),pocket_positions(coat)]))
	if coat.shaped_sleeve:
		check(maximum_stretch<3.,"rounded sleeve avoids a stretched seam during sprint, reversal and jump (peak %.2f)"%maximum_stretch)
	quit(int(failed))
