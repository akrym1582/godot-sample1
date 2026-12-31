extends SceneTree

func _initialize() -> void:
	var profile := SkeletonProfileHumanoid.new()
	var output := {}
	for i in profile.bone_size:
		var name := profile.get_bone_name(i)
		var pose := profile.get_reference_pose(i)
		output[String(name)] = {"parent":String(profile.get_bone_parent(i)),
			"basis":[vec(pose.basis.x),vec(pose.basis.y),vec(pose.basis.z)],
			"origin":vec(pose.origin)}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			var map := BoneMap.new()
			map.profile = profile
			for name in output:
				if name!="Jaw":
					map.set_skeleton_bone_name(name,name)
			if ResourceSaver.save(map,arg.trim_prefix("--map="))!=OK:
				push_error("Cannot save BoneMap")
				quit(1)
				return
	print(JSON.stringify(output))
	quit()

func vec(v: Vector3) -> Array[float]:
	return [v.x,v.y,v.z]
