extends "res://tests/motion_lab.gd"
## Exercise the regular Motion Lab sampler and verify the keyed local rotation
## after the 80-to-91 bone conversion for both display meshes.

const PACKER := preload("res://tools/motion/pack_lab.gd")

func palm_angle(rig: Skeleton3D, side: String) -> float:
	var wrist := rig.get_bone_global_pose(rig.find_bone(side+"Hand")).origin
	var elbow := rig.get_bone_global_pose(rig.find_bone(side+"LowerArm")).origin
	var index := rig.get_bone_global_pose(rig.find_bone(side+"IndexProximal")).origin
	var little := rig.get_bone_global_pose(rig.find_bone(side+"LittleProximal")).origin
	return rad_to_deg((wrist-elbow).angle_to((index+little)*.5-wrist))

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab = current_scene.lab
	await wait_layout()
	var stage = lab.stage
	var rig: Skeleton3D = stage.actor.rig
	var pose = stage.actor.motion.pose_space
	var studied := 0
	for near in [true,false]:
		stage.near_view=near
		stage.update_view()
		var valid := true
		var max_error := 0.
		studied=0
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
					valid=valid and readback.is_finite()
					max_error=maxf(max_error,rad_to_deg(q.angle_to(readback)))
			if lab.selected.id=="UAL1_Roll":
				check(absf(palm_angle(rig,"Left")-10.41)<1. and absf(palm_angle(rig,"Right")-12.49)<1.,"Forward roll ends relaxed, near "+str(near))
		check(valid and max_error<.10 and studied>0 and stage.actor.close==near,
			"all external entries, %d full finger sets, max error %.3f°, near %s" %[studied,max_error,near])
	quit(int(failed))
