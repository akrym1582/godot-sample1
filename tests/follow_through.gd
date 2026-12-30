extends "res://tests/axis.gd"

# The angle between successive fabric bands is invariant to a rigid arm
# transform. Project the middle onto the upper-to-tip chord to measure
# lateral bow without dividing by cloth height during a fast swing.
func shape(patches: Array, poses: Array[Transform3D], side: String) -> Vector2:
	var a := centre(patches[0],poses)
	var b := centre(patches[1],poses)
	var c := centre(patches[2],poses)
	var bow := b-Geometry3D.get_closest_point_to_segment(b,a,c)
	var local := bone("Elbow"+side).basis.inverse()*bow
	return Vector2(rad_to_deg((a-b).angle_to(b-c)),local.x)

func observe(cloth: Array, radius: int, dash: bool) -> void:
	var hud: Control = current_scene.controls
	var stick: Vector2 = hud.center()
	touch(stick+Vector2.UP*radius,true,1)
	if dash: touch(hud.dash_center(),true,2)
	var samples := []
	var cycles := 0.
	var phase := 0.
	var head_change := 0.
	var start: Vector3
	var speed := 0.
	for t in 180:
		if t==115:
			touch(stick,false,1)
			if dash: touch(hud.dash_center(),false,2)
		await physics_frame
		var poses: Array[Transform3D] = []
		for i in actor.rig.get_bone_count():
			poses.append(actor.rig.get_bone_global_pose(i))
		var head := bone("Head").origin
		var l := shape(cloth[0],poses,"L")
		var r := shape(cloth[1],poses,"R")
		samples.append([head.x,head.y,l.x,l.y,r.x,r.y])
		if t==25: start = current_scene.player.position
		if t>25 and t<112:
			cycles += fposmod(actor.motion.phase-phase,1.)
			if t>=27:
				head_change = maxf(head_change,absf(head.x-2.*samples[t-1][0]+samples[t-2][0]))
		if t==111: speed = start.distance_to(current_scene.player.position)*60./86.
		phase = actor.motion.phase
	var steps := cycles*120.*60./86.
	var ranges := []
	for i in 6: ranges.append(span(samples,i,25,112))
	print("Travel m/s, steps/min, peak head second difference m, head XY m, left/right bend deg and bow m ",[speed,steps,head_change,ranges])
	if radius<65:
		check(speed>.7 and speed<.8 and steps>90. and steps<135.,"partial stick slows the beat without losing speed")
		return
	check(ranges[0]<.05 and ranges[1]<.07 and head_change<(.006 if dash else .002),"continuous upper body across support changes")
	for i in [2,4]:
		check(ranges[i]>12. and ranges[i]<48. and (dash or ranges[i+1]>.01),"sleeve flexes across and along swing")
		check(span(samples,i,170,180)<.6,"fold settles after release")

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(24)
	actor = current_scene.model
	for near in [false,true]:
		current_scene.home()
		if near: current_scene.change_distance(-200)
		await frames(80)
		var cloth := [bands("L",near),bands("R",near)]
		await observe(cloth,65,false)
		await observe(cloth,65,true)
		await observe(cloth,27,false)
	quit(1 if failed else 0)
