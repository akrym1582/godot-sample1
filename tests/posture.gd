extends "res://tests/secondary.gd"

func bone(key: String) -> Transform3D:
	return actor.rig.get_bone_global_pose(actor.rig.find_bone(key))

func sample_gait(rate: int, running: bool) -> void:
	var both := 0
	var opposite := 0
	var counter := 0
	var samples := 0
	var head := Vector2(INF,-INF)
	var elbow := Vector2(INF,-INF)
	var rows := edges()
	var safe := true
	var start: Vector3 = current_scene.player.position
	# Same 1 s walk and 73/60 s dash at each tick rate. Skip the
	# first 300/250 ms for steady-state proportions, not for clearance.
	var ticks := roundi(rate*73./60.) if running else rate
	for t in ticks:
		await physics_frame
		safe = safe and clearance(rows)
		if t<roundi(rate*(.25 if running else .30)):
			continue
		var left := bone("ArmL").origin.z
		var right := bone("ArmR").origin.z
		var wrist_l := bone("HandL").origin.z
		var wrist_r := bone("HandR").origin.z
		var foot := bone("FootL").origin.z-bone("FootR").origin.z
		if minf(wrist_l-left,wrist_r-right)>.05:
			both += 1
		if ((wrist_l-left)-(wrist_r-right))*foot<0.:
			opposite += 1
		if (left-right)*(bone("ThighL").origin.z-bone("ThighR").origin.z)<0.:
			counter += 1
		var yaw := bone("Head").basis.get_euler().y
		head = Vector2(minf(head.x,yaw),maxf(head.y,yaw))
		var flex := actor.rig.get_bone_pose_rotation(actor.rig.find_bone("ElbowR")).get_angle()
		elbow = Vector2(minf(elbow.x,flex),maxf(elbow.y,flex))
		samples += 1
	var label := "%s Hz %s" % [rate,"dash" if running else "walk"]
	print(label," frames ",samples," both ",both," opposite ",opposite," counter ",counter," yaw ",head.y-head.x," elbow ",elbow.y-elbow.x)
	check(safe,label+" cloth")
	check(both<samples*.30 and opposite>samples*.75,label+" alternating arms")
	check(counter>samples*.68 and head.y-head.x<.05,label+" shoulder and head")
	check(elbow.y-elbow.x>(.38 if running else .15),label+" elbow excursion")
	var expected := (8. if running else 2.15)*ticks/rate
	check(absf(current_scene.player.position.x-start.x-expected)<.06,label+" travel")

func run() -> void:
	var saved := Engine.physics_ticks_per_second
	for rate in [30,60,90]:
		Engine.physics_ticks_per_second = rate
		change_scene_to_file("res://main.tscn")
		await scene_changed
		await frames(12)
		actor = current_scene.model
		var hud: Control = current_scene.controls
		touch(hud.center()+Vector2.RIGHT*65,true,1)
		await sample_gait(rate,false)
		touch(hud.dash_center(),true,2)
		await sample_gait(rate,true)
		touch(hud.center(),false,1)
		touch(hud.dash_center(),false,2)
		await frames(rate/2)
		check(actor.motion.state=="Idle","recover to idle at %d Hz"%rate)
	Engine.physics_ticks_per_second = saved
	quit(1 if failed else 0)
