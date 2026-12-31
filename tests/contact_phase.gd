extends "res://tests/rig.gd"

const CONTACT := .004

func percentile(samples: Array, fraction: float) -> float:
	samples.sort()
	if samples.is_empty():
		return INF
	var index := (samples.size()-1)*fraction
	return lerpf(samples[floori(index)],samples[ceili(index)],fposmod(index,1.))

func contact_event(traces: Array, entering: bool) -> Array:
	var velocity := []
	var acceleration := []
	for foot in 2:
		for tick in range(39,175):
			var prior: bool = traces[tick-1][3+foot]<CONTACT
			var planted: bool = traces[tick][3+foot]<CONTACT
			if prior==planted or planted!=entering:
				continue
			var angle := 6-foot
			for sample in range(tick-2,tick+3):
				var now: float = traces[sample][angle]-traces[sample-1][angle]
				var old: float = traces[sample-1][angle]-traces[sample-2][angle]
				velocity.append(absf(now)*60.)
				acceleration.append(absf(now-old)*3600.)
	return [velocity.size(),percentile(velocity,.95),percentile(acceleration,.95)]

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	actor = current_scene.model
	var game := current_scene
	var stick: Vector2 = game.controls.center()
	game.set_process(false)
	for near in [false,true]:
		game.home()
		await frames(14)
		actor.update_detail(2.7 if near else 4.8)
		cache_boots()
		drift.clear()
		var contact_ticks := 0
		var traces := []
		var minimum := INF
		var steady_minimum := INF
		var steady_pairs := 0
		for tick in 260:
			match tick:
				8: touch(stick+Vector2.UP*68,true,1)
				178: drag(stick+Vector2.DOWN*68,1)
				221: touch(stick,false,1)
			await physics_frame
			var h := heights(true)
			var window := "start" if tick<38 else ("walk" if tick<178 else ("turn" if tick<221 else "stop"))
			minimum = minf(minimum,minf(h.x,h.y))
			if window=="walk":
				contact_ticks += int(minf(h.x,h.y)<CONTACT)
				steady_minimum = minf(steady_minimum,minf(h.x,h.y))
			if tick==177: steady_pairs = drift.size()
			var phase: float = actor.motion.phase
			var hip: float = actor.rig.get_bone_global_pose(actor.motion.ids.Pelvis).origin.y
			var knees := []
			for side in ["L","R"]:
				var q: Quaternion = actor.motion.pose_space.get_bone_pose_rotation(actor.motion.ids["Knee"+side])
				knees.append(rad_to_deg(q.get_angle()))
			traces.append([tick,window,phase,h.x,h.y,knees[0],knees[1],hip,actor.motion.reach_depth,
				int(actor.motion.plants.R.held),int(actor.motion.plants.L.held),game.player.velocity.z])
		var strike := contact_event(traces,true)
		var release := contact_event(traces,false)
		var slide := percentile(drift.slice(0,steady_pairs),.95)
		print("CONTACT ",JSON.stringify({"near":near,"strike":strike,"toe_off":release,"steady_ticks":contact_ticks,
			"steady_pairs":steady_pairs,"lowest_mm":minimum*1000.,"slide_p95_mm":slide*1000.}))
		if "--trace-contact" in OS.get_cmdline_user_args():
			print("CONTACT TRACE ",JSON.stringify({"near":near,"samples":traces,"steady_ticks":contact_ticks,
				"steady_pairs":steady_pairs,"min":minimum}))
		check(actor.rig.get_bone_count()==91,"one default rig during contact sweep")
		check(contact_ticks==140 and steady_pairs>=2400 and minimum>-.009 and steady_minimum<.004,
			"continuous skinned boot support during walking")
		check(strike[0]>=15 and release[0]>=15 and strike[2]<22000. and release[2]<29000.,
			"bounded knee acceleration at heel strike and toe-off")
		check(game.player.velocity.length()<.03 and actor.motion.state=="Idle","settles after reversal")
	quit(int(failed))
