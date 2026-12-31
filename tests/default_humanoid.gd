extends "res://tests/rig.gd"

func percentile(samples: Array[float], fraction: float) -> float:
	samples.sort()
	return samples[int((samples.size()-1)*fraction)] if not samples.is_empty() else INF

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	actor = current_scene.model
	var human := actor.find_children("*","Skeleton3D",true,false)
	human.erase(actor.coat)
	human.erase(actor.tube)
	check(human.size()==1 and actor.rig.get_bone_count()==91 and actor.coat!=null and actor.tube!=null,
		"default 91-bone human, sleeve and hakama solvers")
	check(actor.coat.woven_sleeve and actor.cloth_profile.id=="traveler-woven-sleeve",
		"direct island startup uses woven Free sleeve")
	if failed:
		quit(1)
		return
	var profile := SkeletonProfileHumanoid.new()
	var named := 0
	for index in profile.bone_size:
		named += int(actor.rig.find_bone(profile.get_bone_name(index))>=0)
	check(named==56,"all 56 Humanoid names in default skeleton")
	var actions = actor.motion.actions
	var expected_count := 8
	expected_count += int("--authored-walk" not in OS.get_cmdline_user_args())
	expected_count += 2*int("--authored-air" not in OS.get_cmdline_user_args())
	check(actions.tracks.size()==expected_count,"authored action set and licensed defaults")
	var game := current_scene
	var hud = game.controls
	var stick: Vector2 = hud.center()
	var jaw := actor.rig.find_bone("Jaw")
	var jaw_rest := actor.rig.get_bone_rest(jaw).basis.get_rotation_quaternion()
	game.set_process(false)
	for near in [false,true]:
		game.home()
		await frames(9)
		touch(stick+Vector2.UP*32,true,1)
		await frames(18)
		check(game.player.velocity.length()>.2 and game.player.velocity.length()<1.0,"low stick gives a slower walk")
		touch(stick,false,1)
		await frames(20)
		game.home()
		await frames(4)
		actor.update_detail(2.7 if near else 4.8)
		cache_boots()
		drift.clear()
		var floor_low := INF
		var floor_high := -INF
		var knee_speed: Array[float] = []
		var knee_min := INF
		var knee_max := 0.
		var last_knee := 0.
		var hip_low := INF
		var hip_high := -INF
		var count := 0
		var cadence := 0.
		var last_phase: float = actor.motion.phase
		var cloth_distance := INF
		touch(stick+Vector2.UP*68,true,1)
		for frame in 169:
			await physics_frame
			if frame==32 or frame==135:
				actor.elapsed = 1.8
				await physics_frame
				var face := actor.meshes[3]
				var blink := face.get_blend_shape_value(0)
				var skin := actor.meshes[2].skin
				actor.update_detail(3.66 if near else 3.34)
				check(actor.close!=near and face.get_blend_shape_value(0)==blink and blink>.9
					and skin==actor.meshes[2].skin,"LOD switch in motion preserves active Blink and retained Skin")
				actor.update_detail(2.7 if near else 4.8)
			if frame<36:
				continue
			count += 1
			var h := heights(true)
			floor_low = minf(floor_low,minf(h.x,h.y))
			floor_high = maxf(floor_high,minf(h.x,h.y))
			var bend: float = actor.motion.pose_space.get_bone_pose_rotation(actor.motion.ids.KneeL).get_angle()
			knee_min = minf(knee_min,bend)
			knee_max = maxf(knee_max,bend)
			if count>1:
				knee_speed.append(absf(bend-last_knee)*60.)
				cadence += fposmod(actor.motion.phase-last_phase,1.)
			last_knee = bend
			last_phase = actor.motion.phase
			var hips := actor.rig.get_bone_global_pose(actor.motion.ids.Pelvis).origin.y
			hip_low = minf(hip_low,hips)
			hip_high = maxf(hip_high,hips)
			for side in 2:
				var tag := "L" if side==0 else "R"
				var elbow: Vector3 = actor.rig.get_bone_global_pose(actor.motion.ids["Elbow"+tag]).origin
				var wrist: Vector3 = actor.rig.get_bone_global_pose(actor.motion.ids["Hand"+tag]).origin
				for point in actor.coat.pos.slice(side*actor.coat.COUNT+actor.coat.W,(side+1)*actor.coat.COUNT):
					cloth_distance = minf(cloth_distance,point.distance_to(Geometry3D.get_closest_point_to_segment(point,elbow,wrist)))
		var selected: bool = actions.active=="Female1Walk"
		var expected := "--authored-walk" not in OS.get_cmdline_user_args()
		check(selected==expected and (not expected or actions.external_weight>.8),"actual selected walk "+String(actions.active))
		var speed: float = game.player.velocity.length()
		check(absf(speed-1.35)<.03 and game.player.is_on_floor(),"everyday walk speed")
		check(actor.rig.get_bone_pose_rotation(jaw).is_equal_approx(jaw_rest),"neutral default Jaw")
		var slide := percentile(drift,.95)
		print("WALK metrics ",JSON.stringify({
			"near":near,"action":actions.active,"samples":count,"speed_mps":speed,"cycle_hz":cadence*60./(count-1),
			"sole_low_mm":floor_low*1000.,"lower_sole_high_mm":floor_high*1000.,
			"slide_pairs":drift.size(),"slide_p95_mm_per_frame":slide*1000.,
			"knee_min_deg":rad_to_deg(knee_min),"knee_max_deg":rad_to_deg(knee_max),
			"knee_speed_p95_deg_per_s":rad_to_deg(percentile(knee_speed,.95)),
			"hip_excursion_mm":(hip_high-hip_low)*1000.,"sleeve_to_arm_mm":cloth_distance*1000.
		}))
		check(floor_low>-.009 and floor_high<.012 and drift.size()>80 and slide<.006,"stable skinned sole contacts")
		drag(stick+Vector2.DOWN*68,1)
		await frames(24)
		check(game.player.velocity.z>1.3 and actor.rig.get_bone_pose_rotation(jaw).is_equal_approx(jaw_rest),"walking direction reversal")
		touch(stick,false,1)
		await frames(28)
		check(game.player.velocity.length()<.03 and actor.motion.state=="Idle","stop after reversal")
	quit(int(failed))
