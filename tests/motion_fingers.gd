extends "res://tests/motion_lab.gd"
## Exercise the regular Motion Lab sampler and verify the keyed local rotation
## after the 80-to-91 bone conversion for both display meshes.

const PACKER := preload("res://tools/motion/pack_lab.gd")
const CUFF_CLIPS := ["UAL1_Roll","UAL1_Spell_Simple_Enter","UAL2_Chest_Open"]

func palm_angle(rig: Skeleton3D, side: String) -> float:
	var wrist := rig.get_bone_global_pose(rig.find_bone(side+"Hand")).origin
	var elbow := rig.get_bone_global_pose(rig.find_bone(side+"LowerArm")).origin
	var index := rig.get_bone_global_pose(rig.find_bone(side+"IndexProximal")).origin
	var little := rig.get_bone_global_pose(rig.find_bone(side+"LittleProximal")).origin
	return rad_to_deg((wrist-elbow).angle_to((index+little)*.5-wrist))

func verify_live_cuffs(lab, stage, near: bool) -> void:
	var tested := 0
	for i in lab.visible_clips.size():
		var id: String = lab.visible_clips[i].id
		if id not in CUFF_CLIPS:
			continue
		lab.select_index(i)
		stage.playing=false
		# Initialize both native panels in the first pose before counting steps.
		stage.draw_pose(1./60.)
		stage.draw_pose(1./60.)
		var start: Array = stage.actor.panel_status()
		var surface = stage.actor.coat.continuous
		var duration: float = stage.clip.length
		var end := ceili(duration*60.)
		var settled := PackedVector3Array()
		for tick in range(1,end+121):
			stage.clock=minf(tick/60.,duration)
			stage.draw_pose(1./60.)
			if tick==end+60:
				settled=surface.pos.duplicate()
		var done: Array = stage.actor.panel_status()
		var valid: bool = stage.actor.close==near and start.size()==5 and done.size()==5
		valid=valid and done[0]=="panel-sweep-v1" and done[2]==done[0] and done[4]==60
		# Fast wrist motion can add native substeps within each physics tick.
		var ticks := end+120
		valid=valid and done[1]-start[1]>=ticks and done[3]-start[3]>=ticks
		var max_drift := 0.
		for side in 2:
			var cuff: PackedInt32Array = surface.rim_loops[side]
			var area := Vector3.ZERO
			for j in cuff.size():
				area+=surface.pos[cuff[j]].cross(surface.pos[cuff[(j+1)%cuff.size()]])*.5
			var span: Vector2i = surface.active_range[side]
			var drift := 0.
			for j in range(span.x,span.y):
				drift+=surface.pos[j].distance_squared_to(settled[j])
			var rms := sqrt(drift/(span.y-span.x))
			max_drift=maxf(max_drift,rms)
			valid=valid and area.is_finite() and area.length()>.0001 and is_finite(rms) and rms<.12
		check(valid,"%s live cuffs held open, final drift %.1f mm, near %s" %[id,max_drift*1000.,near])
		tested+=1
	check(tested==CUFF_CLIPS.size(),"complete live cuff comparison")

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab = current_scene.lab
	await wait_layout()
	var stage = lab.stage
	var rig: Skeleton3D = stage.actor.rig
	var pose = stage.actor.motion.pose_space
	var unkeyed := -1
	for i in lab.visible_clips.size():
		var entry: Dictionary = lab.visible_clips[i]
		if entry.source!="Actions.glb" and not lab.catalog.sources[entry.source].get("finger_tracks",false):
			unkeyed = i
			break
	check(lab.visible_clips.size()==72 and unkeyed>=0 and rig.get_bone_count()==91,
		"complete catalog and canonical skeleton with a fingerless reference")
	if unkeyed<0:
		quit(1)
		return
	for near in [true,false]:
		stage.near_view=near
		stage.update_view()
		var valid := true
		var max_error := 0.
		var max_rig_error := 0.
		var max_switch_error := 0.
		var moving := 0
		var studied := 0
		for i in lab.visible_clips.size():
			lab.select_index(i)
			stage.playing=false
			var clip: Animation = stage.clip
			var expected: bool = lab.catalog.sources[lab.selected.source].get("finger_tracks",false)
			# Project-owned Actions retain their existing authoring policy.
			if lab.selected.source=="Actions.glb": continue
			var fingers := {}
			for track in clip.get_track_count():
				var bone: String = clip.track_get_path(track).get_subname(0)
				if PACKER.is_finger(bone) and clip.track_get_type(track)==Animation.TYPE_ROTATION_3D:
					fingers[bone]=track
			valid=valid and fingers.size()==(30 if expected else 0)
			if not expected: continue
			studied+=1
			var first := {}
			var variation := 0.
			for frame in 9:
				stage.clock=frame*clip.length/8.
				stage.sample_joints()
				for bone in fingers:
					var id: int = stage.actor.motion.ids.get(bone,-1)
					if id<0:
						valid=false
						continue
					var q := clip.rotation_track_interpolate(fingers[bone],stage.clock).normalized()
					var readback: Quaternion = pose.get_bone_pose_rotation(id).normalized()
					var rendered := rig.get_bone_pose_rotation(id).normalized()
					var canonical := ((pose.before_q[id] as Quaternion)*q*(pose.after_q[id] as Quaternion)).normalized()
					valid=valid and readback.is_finite() and rendered.is_finite()
					max_error=maxf(max_error,rad_to_deg(q.angle_to(readback)))
					max_rig_error=maxf(max_rig_error,rad_to_deg(canonical.angle_to(rendered)))
					if frame==0:
						first[bone]=rendered
					else:
						variation=maxf(variation,rad_to_deg(rendered.angle_to(first[bone])))
			if lab.selected.id=="UAL1_Roll":
				check(absf(palm_angle(rig,"Left")-10.41)<1. and absf(palm_angle(rig,"Right")-12.49)<1.,"Forward roll ends relaxed, near "+str(near))
			if variation>1.:
				moving+=1
			lab.select_index(unkeyed)
			stage.playing=false
			for bone in fingers:
				var id: int = stage.actor.motion.ids.get(bone,-1)
				if id<0: continue
				var neutral := rig.get_bone_rest(id).basis.get_rotation_quaternion().normalized()
				var rendered := rig.get_bone_pose_rotation(id).normalized()
				max_switch_error=maxf(max_switch_error,rad_to_deg(neutral.angle_to(rendered)))
		check(valid and max_error<.10 and max_rig_error<.10 and studied==29 and moving>0 and stage.actor.close==near,
			"canonical fingers, %d full finger sets, %d moving clips, max errors %.3f° legacy and %.3f° rig, near %s" %[
				studied,moving,max_error,max_rig_error,near])
		check(max_switch_error<.10,"29 keyed-to-fingerless switches reset to rest, max error %.3f°, near %s" %[max_switch_error,near])
		verify_live_cuffs(lab,stage,near)
	quit(int(failed))
