extends "res://tests/axis.gd"

# Same 30 Hz observation grid, independent of the physics step.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	if "--shift" in OS.get_cmdline_user_args():
		# A different idle phase exposed over-lift near the forward reversal.
		await frames(40)
	actor = current_scene.model
	for rate in [30,60,90]:
		Engine.physics_ticks_per_second = rate
		for near in [false,true]:
			await measure_turn(rate,near)
			for sheet in actor.motion.sheets:
				check(sheet.points.size()==25 and sheet.last_h>0., "both sleeve grids active")
		probe_sheet(1./rate)
	# HOME or relocation must not stretch the panel across the old world.
	if not "panels" in actor.motion:
		check(false,"world-space panels available")
		quit(1)
		return
	for panel in actor.motion.panels:
		panel.advance(Vector3.ONE*200.,Transform3D.IDENTITY,Vector3.ZERO,1.,.4)
		check(panel.mid.is_equal_approx(Vector3.DOWN*.19) and panel.tip.is_equal_approx(Vector3.DOWN*.24) and panel.tip_v.is_zero_approx(),"long frame resets suspended cloth")
		panel.edge(Vector3.ONE,Vector3.FORWARD,Vector3.UP,.016)
		check(panel.rib.is_zero_approx() and panel.leaf.is_zero_approx() and panel.trailing.is_zero_approx(),"edge reattaches without stale momentum")
		panel.edge(Vector3.ONE*30.,Vector3.FORWARD,Vector3.UP,.016)
		check(panel.rib.is_zero_approx() and panel.velocity.is_zero_approx(),"no edge impulse on teleport")
	quit(1 if failed else 0)

func measure_turn(rate: int, near: bool) -> void:
	current_scene.home()
	if near: current_scene.change_distance(-200)
	await frames(rate)
	var hud: Control = current_scene.controls
	var stick: Vector2 = hud.center()
	var cloth := [bands("L",near),bands("R",near)]
	var rows := edges()
	# Split the same middle patch along its rest width. Measure the
	# skinned contribution of the new rail relative to its parent.
	var strips := []
	var peak_wave := Vector2.ZERO
	var settled := Vector2.ZERO
	var low := Vector2(INF,INF)
	var high := -low
	for slot in 2:
		var pair := [[],[]]
		for row in cloth[slot][1]:
			var z: float = actor.rig.get_bone_global_rest(row[0][0]).origin.z+row[0][1].z
			if slot==1: z += .168
			if z<.01: pair[0].append(row)
			if z>.08: pair[1].append(row)
		check(not pair[0].is_empty() and not pair[1].is_empty(),"both edges sampled")
		strips.append(pair)
	cache_boots()
	var prev := {}
	var before := {}
	var slip := []
	var safe := true
	var gaps := Vector3.ONE
	var gravity := Vector2.ZERO
	var peak := Vector2.ZERO
	var skirt := Vector2.ONE
	var proxy_blade := INF
	var knee_gap := INF
	var motion := Vector2.ZERO
	var at_rest := 0.
	for i in 110:
		match i:
			2: touch(stick+Vector2.UP*65,true,1)
			20: drag(stick+Vector2.DOWN*65,1)
			36,80: touch(stick,false,1)
			39: touch(stick+Vector2.UP*65,true,1)
			56: drag(stick+Vector2.LEFT*65,1)
			60: touch(hud.dash_center(),true,2)
			70: drag(stick+Vector2.RIGHT*65,1)
			75: touch(hud.dash_center(),false,2)
		for j in int(rate/30.):
			await physics_frame
			safe = clearance(rows) and safe
		if i<60:
			heights(true)
			for k in previous:
				if k in prev and k in before:
					slip.append(previous[k].distance_to(prev[k])*1000.)
			before = prev
			prev = previous
		var poses: Array[Transform3D] = []
		for k in actor.rig.get_bone_count():
			poses.append(actor.rig.get_bone_global_pose(k))
		var guide := poses.duplicate()
		for side in ["L","R"]:
			guide[actor.rig.find_bone("Rib"+side)] = bone("Fold"+side)
			guide[actor.rig.find_bone("Leaf"+side)] = bone("Cuff"+side)
		var waist := bone("Pelvis")
		var unforced := poses.duplicate()
		for slot in 2:
			var side := "L" if slot==0 else "R"
			var key := "Hem"+side
			var id := actor.rig.find_bone(key)
			var spring: Vector3 = actor.motion.springs[key][0]
			var bind := actor.rig.get_bone_rest(id)
			bind.basis = Basis.from_euler(Vector3(spring.x,0.,spring.z))
			unforced[id] = bone("Thigh"+side)*bind
			for k in 5:
				unforced[actor.rig.find_bone("Fan"+str(k)+key)] = unforced[id]
			var panel = actor.motion.skirts[slot]
			var pin: Vector3 = actor.rig.global_transform*waist*(panel.pattern[2]-actor.motion.rest.Pelvis)
			safe = safe and panel.points[2].distance_to(pin)<.0001
			for node in panel.points: safe = safe and node.is_finite()
			if slot==0:
				var basis := actor.rig.global_transform*waist
				var start: Vector3 = basis*(Vector3(.243,.9,-.014)-actor.motion.rest.Pelvis)
				var end: Vector3 = basis*(Vector3(.517,.46,-.407)-actor.motion.rest.Pelvis)
				for k in range(5,25):
					var p: Vector3 = panel.points[k]
					proxy_blade = minf(proxy_blade,p.distance_to(Geometry3D.get_closest_point_to_segment(p,start,end)))
		var pelvis := waist.affine_inverse()
		var chest := bone("Spine").affine_inverse()
		for row: Array in rows:
			if not row[0].begins_with("Hem"): continue
			var pt := Vector3.ZERO
			var without := Vector3.ZERO
			for k in range(1,row.size()):
				var b: Array = row[k]
				pt += (poses[b[0]]*b[1])*b[2]
				without += (unforced[b[0]]*b[1])*b[2]
			var d := pt.distance_to(without)
			var slot := 0 if row[0]=="HemL" else 1
			motion[slot] = maxf(motion[slot],d)
			if i>=105: at_rest = maxf(at_rest,d)
			knee_gap = minf(knee_gap,pt.distance_to(bone("Knee"+row[0].right(1)).origin))
			var local: Vector3 = pelvis*pt+actor.motion.rest.Pelvis
			var blade := Geometry3D.get_closest_point_to_segment(local,Vector3(.243,.9,-.014),Vector3(.517,.46,-.407))
			var thigh := bone("Thigh"+row[0].right(1)).affine_inverse()*pt
			skirt = skirt.min(Vector2(Vector2(thigh.x,thigh.z).length(),local.distance_to(blade)))
		for slot in 2:
			var side := "L" if slot==0 else "R"
			var back: Array = strips[slot][0]
			var lip: Array = strips[slot][1]
			var wave := centre(back,poses)-centre(lip,poses)-centre(back,guide)+centre(lip,guide)
			peak_wave[slot] = maxf(peak_wave[slot],wave.length())
			if i<80:
				low[slot] = minf(low[slot],wave.z)
				high[slot] = maxf(high[slot],wave.z)
			elif i==100:
				settled[slot] = wave.z
			elif i==109:
				settled[slot] = absf(wave.z-settled[slot])
			var wrist := bone("Hand"+side).origin
			var elbow := bone("Elbow"+side).origin
			var drop := actor.rig.global_basis*(centre(cloth[slot][2],poses)-centre(cloth[slot][0],poses))
			var tilt := rad_to_deg(drop.angle_to(Vector3.DOWN))
			if i>=8 and i<20: peak[slot] = maxf(peak[slot],tilt)
			if i>=105: gravity[slot] = maxf(gravity[slot],tilt)
			for patch in [cloth[slot][1],cloth[slot][2]]:
				for row in patch:
					var pt := Vector3.ZERO
					for b in row: pt += (poses[b[0]]*b[1])*b[2]
					var local: Vector3 = pelvis*pt+actor.motion.rest.Pelvis
					var blade := Geometry3D.get_closest_point_to_segment(local,Vector3(.243,.9,-.014),Vector3(.517,.46,-.407))
					var arm := Geometry3D.get_closest_point_to_segment(pt,elbow,wrist)
					var p := chest*pt
					gaps = gaps.min(Vector3(pt.distance_to(arm),local.distance_to(blade),Vector2(p.x,p.z).length()))
	print("Width differential peak/Z span/rest drift mm ",peak_wave*1000.," ",(high-low)*1000.," ",settled*1000.)
	check((high-low).x>.005 and (high-low).y>.005 and peak_wave.length()<.1,"graded edge deformation")
	check(settled.length()<.003,"selvage settles after release")
	check(slip.size()>500,"persistent boot contact samples")
	if slip.is_empty(): return
	slip.sort()
	check(slip[int(.95*slip.size())]<120.,"three-sample world contact through reversal")
	print("Turn ",rate," near ",near," samples ",slip.size()," p95/max mm ",[slip[int(.95*slip.size())],slip[-1]]," arm/blade/trunk mm ",gaps*1000.," rest degrees ",gravity)
	print("Left pleat proxy to blade axis mm ",proxy_blade*1000.)
	check(proxy_blade>.0519,"left skirt clears scabbard capsule")
	print("Pleat peak L/R, settled and knee mm ",motion*1000.," ",at_rest*1000.," ",knee_gap*1000.)
	check(minf(motion.x,motion.y)>.005 and motion.length()<.055,"two free hems displace actual skin without overextension")
	check(at_rest<.001 and knee_gap>.068,"pleats settle and clear knee")
	print("Hem leg/blade mm ",skirt*1000.," peak walk tilt ",peak)
	check(skirt.x>.044 and skirt.y>.026,"hem clears thigh and blade cores")
	check(safe,"turning sleeve, hair and pleat clearance")
	check(gaps.x>.024 and gaps.y>.026 and gaps.z>.10,"mid and tip clearance from inner volumes")
	check(peak.x<46. and peak.y<32. and peak.y>gravity.y+5.,"free panel lifts and falls without flipping")
	check(gravity.is_finite() and maxf(gravity.x,gravity.y)<14.,"hanging after stop")

func probe_sheet(dt: float) -> void:
	var sheet := preload("res://avatar/sheet.gd").new()
	var guide := sheet.pattern.duplicate()
	var far := Vector3.ONE*3.
	# Pin and release a moving seam above a stationary blade.
	var blade := Vector3(0.,-.3,0.)
	var peak := 0.
	var safe := true
	for tick in roundi(2./dt):
		for i in 5:
			guide[i].z = sheet.pattern[i].z+(.04 if tick*dt<.18 and tick>0 else 0.)
		sheet.solve(Transform3D.IDENTITY,guide,far,far+Vector3.UP,far,blade,blade+Vector3.FORWARD,true,dt)
		if tick==0: continue
		for i in 5: safe = safe and sheet.points[i].is_equal_approx(guide[i])
		for i in range(5,25):
			var p := sheet.points[i]
			var hit := Geometry3D.get_closest_point_to_segment(p,blade,blade+Vector3.FORWARD)
			safe = safe and p.is_finite() and p.distance_to(hit)>.0519
		peak = maxf(peak,absf(sheet.points[22].z-guide[2].z))
	check(safe and peak>.01 and peak<.3,"seam pins, moving hem and scabbard projection")
	for pause in [dt,.4]:
		if pause==dt:
			for i in 25: guide[i].x += 10.
		else:
			guide[24].z += .01
		sheet.solve(Transform3D.IDENTITY,guide,far,far+Vector3.UP,far,blade,blade+Vector3.FORWARD,true,pause)
		check(sheet.points==guide and sheet.prev==guide,"sheet resets without impulse on teleport or long frame")
