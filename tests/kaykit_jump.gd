extends "res://tests/motion_lab.gd"
## Use the normal catalog through clip switches and the final 91-bone rig.
const PACKER := preload("res://tools/motion/pack_lab.gd")

func select_motion(lab, id: String) -> bool:
	for i in lab.visible_clips.size():
		if lab.visible_clips[i].id==id:
			lab.select_index(i)
			return true
	return false

func verify_articulated_fingers(lab, stage, near: bool) -> void:
	check(select_motion(lab,"UAL2_Chest_Open"),"select authored-source grip")
	stage.playing=false
	var rig: Skeleton3D=stage.actor.rig
	var fingers := 0
	for track in stage.clip.get_track_count():
		var bone: String=stage.clip.track_get_path(track).get_subname(0)
		if PACKER.is_finger(bone) and stage.clip.track_get_type(track)==Animation.TYPE_ROTATION_3D:
			fingers+=1
	check(fingers==30,"all 30 source finger channels survive packaging")
	var first := {}
	var swing := 0.
	for phase in [.05,.35,.65,.95]:
		stage.clock=float(stage.clip.length)*phase
		stage.draw_pose(1./60.)
		for side in ["Left","Right"]:
			for name in ["ThumbProximal","IndexProximal","MiddleProximal","RingProximal","LittleProximal"]:
				var id := rig.find_bone(side+name)
				var rotation := rig.get_bone_pose_rotation(id)
				if phase==.05: first[id]=rotation
				swing=maxf(swing,rad_to_deg(rotation.angle_to(first[id])))
	check(swing>1. and verify_native(stage.actor,near),"articulated finger rotations reach the 91-bone rig")
	print("KAYKIT_ARTICULATED near=",near," tracks=",fingers," swing_deg=",swing)

func check_rest_fingers(rig: Skeleton3D) -> bool:
	for i in rig.get_bone_count():
		var name := rig.get_bone_name(i)
		if "Phalanx" in name or name.contains("Proximal") or name.contains("Intermediate") or name.contains("Distal") or name.contains("Metacarpal"):
			var rest := rig.get_bone_rest(i).basis.get_rotation_quaternion()
			if absf(rest.dot(rig.get_bone_pose_rotation(i)))<.99999:
				return false
	return true

func verify_native(actor, near: bool) -> bool:
	var status: Array = actor.panel_status()
	return actor.close==near and actor.rig.get_bone_count()==91 and status.size()==5 and status[0]=="panel-sweep-v1" and status[2]==status[0] and mini(status[1],status[3])>0 and status[4]==60

func verify_short_jump(stage, near: bool) -> void:
	var rig: Skeleton3D = stage.actor.rig
	var landing := []
	var first := {}
	var rotation_range := {"Left":0., "Right":0.}
	var duration: float = stage.clip.length
	var end := ceili(duration*60.)
	var surface = stage.actor.coat.continuous
	var native_start: Array = stage.actor.panel_status()
	check(stage.passive_wrists,"short jump uses the passive wrist policy in Motion Lab")
	stage.passive_wrists=false
	stage.clock=duration
	stage.sample_joints()
	for side in ["L","R"]:
		var raw: Dictionary=stage.wrist_profile.measure(side)
		check(rad_to_deg(raw.flex)>40.,"donor landing motion is retained in the bank")
	stage.passive_wrists=true
	var settled := PackedVector3Array()
	for tick in range(1,end+121):
		stage.clock=minf(duration,tick/60.)
		stage.draw_pose(1./60.)
		if tick==end+60: settled=surface.pos.duplicate()
		if tick<=end:
			for side in ["Left","Right"]:
				var hand := rig.find_bone(side+"Hand")
				var wrist := rig.get_bone_global_pose(hand).origin
				var elbow := rig.get_bone_global_pose(rig.find_bone(side+"LowerArm")).origin
				var knuckle := rig.get_bone_global_pose(rig.find_bone(side+"MiddleProximal")).origin
				var rotation := rig.get_bone_pose_rotation(hand)
				if tick==1: first[side]=rotation
				rotation_range[side]=maxf(rotation_range[side],rad_to_deg(rotation.angle_to(first[side])))
				if tick==end: landing.append(rad_to_deg((wrist-elbow).angle_to(knuckle-wrist)))
		if tick%10==0: await process_frame
	var native_end: Array = stage.actor.panel_status()
	check(landing.size()==2 and landing.min()>18. and landing.max()<33. and rotation_range.Left>20. and rotation_range.Right>20.,"short jump keeps movement and relaxes the held landing")
	check(verify_native(stage.actor,near) and mini(native_end[1]-native_start[1],native_end[3]-native_start[3])>=end+119,
		"native short jump through two seconds of settling")
	var worst := 0.
	for side in 2:
		var span: Vector2i = surface.active_range[side]
		var ring: PackedInt32Array = surface.rim_loops[side]
		var area := Vector3.ZERO
		for j in ring.size(): area+=surface.pos[ring[j]].cross(surface.pos[ring[(j+1)%ring.size()]])*.5
		var delta := 0.
		for i in range(span.x,span.y): delta+=surface.pos[i].distance_squared_to(settled[i])
		var rms := sqrt(delta/(span.y-span.x))
		check(is_finite(rms) and rms<.12 and area.is_finite() and area.length()>.0001,"settled pouch and open cuff")
		worst=maxf(worst,rms)
	print("SHORT_JUMP near=",near," landing=",landing," swing=",rotation_range," settled_max_mm=",worst*1000.," native=",native_end)

func run() -> void:
	change_scene_to_file("res://motion_lab/boot.tscn")
	await scene_changed
	var lab = current_scene.lab
	await wait_layout()
	var stage = lab.stage
	for near in [true,false]:
		stage.near_view=near
		stage.update_view()
		verify_articulated_fingers(lab,stage,near)
		check(select_motion(lab,"UAL1_Roll"),"start switch from an articulated finger clip")
		stage.playing=false
		stage.clock=float(stage.clip.length)*.4
		stage.draw_pose(1./60.)
		var tested := 0
		for entry: Dictionary in lab.catalog.clips:
			if lab.catalog.sources[entry.source].kind!="KayKit": continue
			check(select_motion(lab,entry.id),"select KayKit clip "+entry.id)
			stage.playing=false
			var wrist_tracks := 0
			for track in stage.clip.get_track_count():
				if stage.clip.track_get_path(track).get_subname(0) in [&"HandL",&"HandR"]: wrist_tracks+=1
			check(stage.clip.get_track_count()==16 and wrist_tracks==2,"both hand tracks with no fabricated fingers")
			check(stage.passive_wrists==bool(entry.get("passive_wrists",false)),"authored gesture or passive wrist policy")
			for phase in [.20,.58,1.0]:
				stage.clock=float(stage.clip.length)*phase
				stage.draw_pose(1./60.)
				check(check_rest_fingers(stage.actor.rig) and verify_native(stage.actor,near),"finger reset and native sleeve after clip switch")
				if stage.passive_wrists:
					for side in ["L","R"]:
						var joint: Dictionary=stage.wrist_profile.measure(side)
						check(joint.flex<deg_to_rad(24.1) and joint.flex>deg_to_rad(-33.1)
							and absf(joint.deviation)<deg_to_rad(21.1)
							and absf(joint.twist)<deg_to_rad(40.1),"continuous passive forearm-relative wrist envelope")
			if entry.id=="KayJump":
				select_motion(lab,entry.id)
				stage.playing=false
				await verify_short_jump(stage,near)
			tested+=1
		check(tested==17,"checked all KayKit clips at this LOD")
	print("KAYKIT_REPLAY_", "FAIL " if failed else "PASS ",OS.get_name())
	quit(int(failed))
