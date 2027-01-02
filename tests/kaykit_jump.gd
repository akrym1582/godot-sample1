extends "res://tests/motion_lab.gd"
## The donor animates the weighted hand beyond its static wrist pivot.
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
		var landing := []
		var first := {}
		var rotation_range := {"Left":0., "Right":0.}
		for tick in 71:
			stage.clock=minf(float(stage.clip.length),tick/60.)
			stage.sample_joints()
			for side in ["Left","Right"]:
				var hand := rig.find_bone(side+"Hand")
				var wrist := rig.get_bone_global_pose(hand).origin
				var rotation := rig.get_bone_pose_rotation(hand)
				if tick==0: first[side]=rotation
				rotation_range[side]=maxf(rotation_range[side],rad_to_deg(rotation.angle_to(first[side])))
				var elbow := rig.get_bone_global_pose(rig.find_bone(side+"LowerArm")).origin
				var knuckle := rig.get_bone_global_pose(rig.find_bone(side+"MiddleProximal")).origin
				if tick==70: landing.append(rad_to_deg((wrist-elbow).angle_to(knuckle-wrist)))
		stage.draw_pose(1./60.)
		var native: Array = stage.actor.panel_status()
		check(stage.actor.close==near and rig.get_bone_count()==91 and landing.size()==2
			and landing.min()>40. and landing.max()<58.
			and rotation_range.Left>20. and rotation_range.Right>20.,
			"source hand swing retained across 71 samples, landing %s degrees, swing %s, near %s" %[landing,rotation_range,near])
		check(native.size()==5 and native[0]=="panel-sweep-v1" and native[2]==native[0]
			and mini(native[1],native[3])>0,"native sleeves run with the rebaked hands")
	quit(int(failed))
