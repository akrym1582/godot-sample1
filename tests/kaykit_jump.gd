extends "res://tests/motion_lab.gd"
## The reviewed donor's wrists stay in bind pose throughout the short jump.
## Run through catalog selection and check the final 91-bone skeleton.

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab = current_scene.lab
	await wait_layout()
	var stage = lab.stage
	for i in lab.visible_clips.size():
		if lab.visible_clips[i].id=="KayJump":
			lab.select_index(i)
			break
	check(lab.selected.id=="KayJump" and not stage.jump_hands,"short jump uses its baked wrist pose")
	stage.playing=false
	var wrist_tracks := 0
	for track in stage.clip.get_track_count():
		var joint: StringName = stage.clip.track_get_path(track).get_subname(0)
		if joint in [&"HandL",&"HandR"]:
			wrist_tracks+=1
	check(stage.clip.get_track_count()==16 and wrist_tracks==2,"body and both wrist tracks without invented fingers")
	for near in [true,false]:
		stage.near_view=near
		stage.update_view()
		var rig: Skeleton3D = stage.actor.rig
		var peak := 0.
		for tick in 71:
			stage.clock=minf(float(stage.clip.length),tick/60.)
			stage.sample_joints()
			for side in ["Left","Right"]:
				var wrist := rig.get_bone_global_pose(rig.find_bone(side+"Hand")).origin
				var elbow := rig.get_bone_global_pose(rig.find_bone(side+"LowerArm")).origin
				var knuckle := rig.get_bone_global_pose(rig.find_bone(side+"MiddleProximal")).origin
				peak=maxf(peak,rad_to_deg((wrist-elbow).angle_to(knuckle-wrist)))
		stage.draw_pose(1./60.)
		var native: Array = stage.actor.panel_status()
		check(stage.actor.close==near and rig.get_bone_count()==91 and peak<16.,
			"short jump wrist follows forearm at all 71 samples, peak %.2f°, near %s" %[peak,near])
		check(native.size()==5 and native[0]=="panel-sweep-v1" and native[2]==native[0]
			and mini(native[1],native[3])>0,"native sleeves run with the rebaked hands")
	quit(int(failed))
