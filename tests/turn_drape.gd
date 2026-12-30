extends "res://tests/axis.gd"

# Same 30 Hz observation grid, independent of the physics step.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	actor = current_scene.model
	for rate in [30,60,90]:
		Engine.physics_ticks_per_second = rate
		for near in [false,true]:
			await measure_turn(rate,near)
	# HOME or relocation must not stretch the panel across the old world.
	if not "panels" in actor.motion:
		check(false,"world-space panels available")
		quit(1)
		return
	for panel in actor.motion.panels:
		panel.advance(Vector3.ONE*200.,Transform3D.IDENTITY,Vector3.ZERO,1.,.4)
		check(panel.mid.is_equal_approx(Vector3.DOWN*.19) and panel.tip.is_equal_approx(Vector3.DOWN*.24) and panel.tip_v.is_zero_approx(),"long frame resets suspended cloth")
	quit(1 if failed else 0)

func measure_turn(rate: int, near: bool) -> void:
	current_scene.home()
	if near: current_scene.change_distance(-200)
	await frames(rate)
	var hud: Control = current_scene.controls
	var stick: Vector2 = hud.center()
	var cloth := [bands("L",near),bands("R",near)]
	var rows := edges()
	cache_boots()
	var prev := {}
	var before := {}
	var slip := []
	var safe := true
	var gaps := Vector3.ONE
	var gravity := Vector2.ZERO
	var peak := Vector2.ZERO
	var skirt := Vector2.ONE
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
		var pelvis := bone("Pelvis").affine_inverse()
		var chest := bone("Spine").affine_inverse()
		for row: Array in rows:
			if not row[0].begins_with("Hem"): continue
			var pt := Vector3.ZERO
			for k in range(1,row.size()):
				var b: Array = row[k]
				pt += (poses[b[0]]*b[1])*b[2]
			var local: Vector3 = pelvis*pt+actor.motion.rest.Pelvis
			var blade := Geometry3D.get_closest_point_to_segment(local,Vector3(.243,.9,-.014),Vector3(.517,.46,-.407))
			var thigh := bone("Thigh"+row[0].right(1)).affine_inverse()*pt
			skirt = skirt.min(Vector2(Vector2(thigh.x,thigh.z).length(),local.distance_to(blade)))
		for slot in 2:
			var side := "L" if slot==0 else "R"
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
	check(slip.size()>500,"persistent boot contact samples")
	if slip.is_empty(): return
	slip.sort()
	check(slip[int(.95*slip.size())]<120.,"three-sample world contact through reversal")
	print("Turn ",rate," near ",near," samples ",slip.size()," p95/max mm ",[slip[int(.95*slip.size())],slip[-1]]," arm/blade/trunk mm ",gaps*1000.," rest degrees ",gravity)
	print("Hem leg/blade mm ",skirt*1000.," peak walk tilt ",peak)
	check(skirt.x>.044 and skirt.y>.026,"hem clears thigh and blade cores")
	check(safe,"turning sleeve, hair and pleat clearance")
	check(gaps.x>.024 and gaps.y>.026 and gaps.z>.10,"mid and tip clearance from inner volumes")
	check(peak.x<46. and peak.y<32. and peak.y>gravity.y+5.,"free panel lifts and falls without flipping")
	check(gravity.is_finite() and maxf(gravity.x,gravity.y)<14.,"hanging after stop")
