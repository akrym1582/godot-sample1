extends "res://tests/rig.gd"

func start_scene() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))

func run() -> void:
	var record := DisplayServer.get_name()!="headless"
	for rate: int in ([60] if record else [30,60,90]):
		Engine.physics_ticks_per_second = rate
		start_scene()
		await scene_changed
		await frames(rate/3)
		actor = current_scene.model
		var hud = current_scene.controls
		if not hud.automatic:
			var mode: Vector2 = hud.mode_button().get_center()
			touch(mode,true,4)
			touch(mode,false,4)
		check(hud.automatic,"Auto run on")
		var stick: Vector2 = hud.center()
		var eye := Camera3D.new()
		current_scene.add_child(eye)
		eye.current = true
		eye.fov = 49
		current_scene.set_process(false)
		var near := rate==60 and not record
		actor.update_detail(2.7 if near else 4.8)
		cache_boots()
		var wrist := int(actor.motion.ids.HandL)
		var last := Vector3.ZERO
		var peak := 0.
		var impulses := 0
		var max_speed := 0.
		var prev_y := 0.
		var continued := true
		var cadence := 0.
		var phase := 0.
		var ticks := 0
		var response := 0.
		var lowest := INF
		var landing := false
		var flight_samples := 0
		var touchdown_samples := 0
		var land_samples := 0
		var landing_floor := Vector2(INF,-INF)
		var ankle_delta := 0.
		var landing_support := 0
		var first_landing := INF
		var previous_boots: Array[Vector3] = []
		var prior_ankle := Vector3.ZERO
		var first_shift := INF
		var folder := "user://sprint-old/" if "--classic-motion" in OS.get_cmdline_user_args() else "user://sprint-new/"
		if record:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
		for k in rate*5:
			var t := k*30./rate
			if k==rate/3: touch(stick+Vector2.UP*68,true,1)
			if k in [2*rate,2*rate+rate/3,2*rate+rate/2]:
				touch(hud.jump_center(),true,2)
				touch(hud.jump_center(),false,2)
			if k==rate*3+rate/2: drag(stick+Vector2.DOWN*68,1)
			if k==rate*4: touch(stick,false,1)
			await physics_frame
			var body: CharacterBody3D = current_scene.player
			var hand := actor.rig.get_bone_global_pose(wrist).origin
			var vy := body.velocity.y
			var boots: Array[Vector3] = [
				actor.rig.get_bone_global_pose(actor.motion.ids.FootR).origin,
				actor.rig.get_bone_global_pose(actor.motion.ids.FootL).origin]
			var world_boots: Array[Vector3] = [actor.global_transform*boots[0],actor.global_transform*boots[1]]
			var action: String = actor.motion.actions.active if actor.motion.actions else ""
			flight_samples += int(action=="Female1Flight")
			touchdown_samples += int(action=="Female1Touchdown")
			if vy>6.5 and vy-prev_y>2.:
				impulses += 1
				if impulses==2:
					response = hand.distance_to(last)
					ankle_delta = boots[1].distance_to(prior_ankle)
					if actor.motion.actions:
						continued = not actor.motion.actions.impulse_from.is_empty()
			if t>70 and t<75: peak = maxf(peak,hand.distance_to(last))
			last = hand
			prev_y = vy
			if actor.motion.state=="Land" and body.is_on_floor():
				landing = true
				var h := heights()
				var low := minf(h.x,h.y)
				landing_floor = Vector2(minf(landing_floor.x,low),maxf(landing_floor.y,low))
				if land_samples==0:
					first_landing = low
					var support := int(h.y<h.x)
					var movement := world_boots[support]-previous_boots[support]
					first_shift = Vector2(movement.x,movement.z).length()
				landing_support += int(low<.008)
				land_samples += 1
			prior_ankle = boots[1]
			previous_boots = world_boots
			max_speed = maxf(max_speed,absf(body.velocity.z))
			if t>35. and t<59.:
				var soles := heights(true)
				lowest = minf(lowest,minf(soles.x,soles.y))
				cadence += fposmod(actor.motion.phase-phase,1.)
				ticks += 1
			phase = actor.motion.phase
			if record and k%2==0:
				actor.update_detail(2.6 if t>=55. and t<105. else 4.8)
				var aim := body.position+Vector3.UP*.94
				var offset := Vector3(-2.75,.125,0.)
				if t>=55. and t<105.:
					offset = Vector3(-2.15,.125,1.15)
				eye.position = aim+offset
				eye.look_at(aim)
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_jpg(folder+"%04d.jpg"%(k/2),.87)!=OK:
					quit(1)
					return
		drift.sort()
		var p95: float = drift[int(drift.size()*.95)] if drift.size()>0 else INF
		print("SPRINT ",[rate,max_speed,cadence*rate/ticks,lowest,drift.size(),p95,impulses,response,peak])
		print("AIR ",JSON.stringify({"rate":rate,"near":near,"flight_samples":flight_samples,"touchdown_samples":touchdown_samples,
			"ground_landing_samples":land_samples,"ground_landing_min_mm":landing_floor.x*1000.,
			"ground_landing_max_mm":landing_floor.y*1000.,"first_landing_mm":first_landing*1000.,
			"landing_support_samples":landing_support,"first_support_ankle_horizontal_mm":first_shift*1000.,"second_ankle_delta_mm":ankle_delta*1000.}))
		if actor.motion.actions and actor.motion.actions.clips.has(&"Female1Flight"):
			check(flight_samples>=rate/4 and touchdown_samples>0,"ACCAD flight and touchdown selected")
			check(land_samples>=rate/10 and landing_floor.x>-.008 and first_landing<.008 and landing_support>=rate/22,
				"planted landing after external flight")
			check(first_shift<.025,"no horizontal support-ankle snap at contact")
		check(impulses==2 and landing and current_scene.player.is_on_floor(),"two launches and one landing")
		check(max_speed>10.9 and lowest>-.006 and lowest<.009,"sprint speed and support")
		if actor.motion.actions:
			check(continued and response<.05 and peak<.09,"continuous wrist through second impulse")
			check(p95<.003 and drift.size()>20,"planted mesh at full Auto run speed")
		check(actor.motion.state=="Idle","gather after reversal")
		drift.clear()
	quit(int(failed))
