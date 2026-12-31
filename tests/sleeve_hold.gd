extends "res://tests/cloth_profiles.gd"

const Coat := preload("res://avatar/kosode.gd")
const Lab := preload("res://motion_lab/lab.gd")

func sleeve_points(coat: Coat) -> Array:
	var mesh := coat.mesh.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = mesh[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh[Mesh.ARRAY_WEIGHTS]
	var result := [[[],[]],[[],[]]]
	var count := [[0,0],[0,0]]
	for i in p.size():
		var v := p[i]
		if absf(v.x)<.143 or absf(v.x)>.343 or v.y<.68 or v.y>1.17:
			continue
		var uv := coat.underarm(v)
		var share := 0.
		for k in range(i*8,i*8+8):
			var j := ids[k]
			var gusset := Coat.GUSSET<=j and j<Coat.GUSSET+Coat.SUPPORT.size()*3*Coat.C
			var pocket := Coat.FIT<=j and j<Coat.FIT+2*Coat.COUNT
			if gusset or pocket or j in Coat.SUPPORT:
				share+=weights[k]
		if share<.33 or (v.y>.83 and uv.z<.18):
			continue
		var side := int(v.x<0.)
		var region := int(v.y<.88)
		if count[side][region]%4==0:
			result[side][region].append([v,ids.slice(i*8,i*8+8),weights.slice(i*8,i*8+8)])
		count[side][region]+=1
	return result

func center(group: Array, coat: Coat) -> Array:
	var sum := Vector3.ZERO
	var back := INF
	var bottom := INF
	for s: Array in group:
		var v := Vector3.ZERO
		for k in 8:
			v+=s[2][k]*(coat.frames[s[1][k]]*s[0])
		sum+=v
		back=minf(back,v.z)
		bottom=minf(bottom,v.y)
	return [sum/maxi(1,group.size()),back,bottom,group.size()]

func record(stage, selection: Array, tick: int, hz: int) -> Array:
	var actor = stage.actor
	var coat: Coat = actor.coat
	var samples := []
	for side in 2:
		var rail := side*Coat.C
		var seam: Vector3 = coat.contact_line[rail+2]
		var guide: Vector3 = coat.contact_line[rail+4]
		var drape: Vector3 = coat.net[side*Coat.PANEL+3*Coat.C+4]
		var shirt := center(selection[side][0],coat)
		var hem := center(selection[side][1],coat)
		var mid: Vector3 = shirt[0]-seam
		var tip: Vector3 = hem[0]-seam
		samples.append([seam.y,seam.z,guide.z,drape.y,drape.z,shirt[0].y,shirt[0].z,shirt[1],hem[0].y,hem[0].z,hem[1],hem[2],
			rad_to_deg(atan2(-mid.z,maxf(.002,-mid.y))),rad_to_deg(atan2(-tip.z,maxf(.002,-tip.y)))])
	return [float(tick)/hz,samples]

func run() -> void:
	var argv := OS.get_cmdline_user_args()
	if argv.size()<4:
		push_error("Usage: -- <30|60|90> <model index> <near|far> <file.jsonl> [panel]")
		quit(1)
		return
	var hz := int(argv[0])
	var index := int(argv[1])
	var models: Array = Registry.read().models
	if hz not in [30,60,90] or index<0 or index>=models.size() or argv[2] not in ["near","far"]:
		push_error("Expected a supported rate, model index and LOD")
		quit(1)
		return
	var near := argv[2]=="near"
	var lab := Lab.new()
	lab.initial_registration=models[index]
	root.add_child(lab)
	current_scene=lab
	var stage = lab.stage
	stage.set_physics_process(false)
	stage.near_view=near
	stage.update_view()
	await frames(4)
	var model = stage.actor
	var coat: Coat = model.coat
	var selected := sleeve_points(coat)
	var pose = model.motion.pose_space
	var times := [0.,0.]
	var farthest := [-INF,-INF]
	for sample in 120:
		stage.clock=stage.clip.length*sample/120.
		stage.sample_joints()
		for side in 2:
			var tag := "L" if side==0 else "R"
			var p: Vector3 = pose.get_bone_global_pose(model.motion.ids["Hand"+tag]).origin
			var a: Vector3 = pose.get_bone_global_pose(model.motion.ids["Arm"+tag]).origin
			if a.z-p.z>farthest[side]:
				farthest[side]=a.z-p.z
				times[side]=stage.clock
	var out := FileAccess.open(argv[3],FileAccess.WRITE)
	if not out:
		push_error("Could not open sleeve trace output")
		quit(1)
		return
	out.store_line(JSON.stringify({"times":times,"wrist_rear_m":farthest,"len":stage.clip.length,"sizes":[[selected[0][0].size(),selected[0][1].size()],[selected[1][0].size(),selected[1][1].size()]]}))
	for hold_side in 2:
		coat.pos.clear()
		model.tube.pos.clear()
		var dt := 1./hz
		for tick in range(-hz,roundi(2.30*hz)):
			var phase: float = times[hold_side]+minf(0.,tick*dt)+maxf(0.,(tick-roundi(1.55*hz))*dt)
			stage.clock=fposmod(phase,stage.clip.length)
			stage.draw_pose(dt)
			if tick in [0,hz,roundi(1.55*hz),roundi(2.25*hz)] and argv.has("panel"):
				var line := []
				var net := []
				var rim_pins := []
				var pocket_net := []
				for v in coat.contact_line: line.append([v.x,v.y,v.z])
				for v in coat.net: net.append([v.x,v.y,v.z])
				for v in coat.pins: rim_pins.append([v.x,v.y,v.z])
				for v in coat.pos: pocket_net.append([v.x,v.y,v.z])
				out.store_line(JSON.stringify({"line":line,"net":net,"pins":rim_pins,"pocket":pocket_net,"tick":tick,"side":hold_side}))
			out.store_line(JSON.stringify([hold_side,record(stage,selected,tick,hz)]))
	out.close()
	quit()
