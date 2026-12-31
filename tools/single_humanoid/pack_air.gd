extends SceneTree
## Pack the airborne and early touchdown poses from the retargeted ACCAD C20.
const Developer := preload("res://tools/single_humanoid/single_traveler.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(1)
		return
	var node := Developer.read_body(args[0])
	var player := node.get_node("AnimationPlayer") as AnimationPlayer
	var raw := player.get_animation("ACCADC20Wrist")
	var hip_track := -1
	for i in raw.get_track_count():
		if raw.track_get_type(i)==Animation.TYPE_ROTATION_3D and raw.track_get_path(i).get_subname(0)==&"Pelvis":
			hip_track = i
	if hip_track<0:
		node.free()
		quit(1)
		return
	var skeleton := node.find_child("Skeleton3D",true,false) as Skeleton3D
	var hips := skeleton.get_bone_rest(skeleton.find_bone("Pelvis")).origin
	var heading := Quaternion(Vector3.UP,raw.rotation_track_interpolate(hip_track,47./60.).get_euler().y)
	var flight := clip_segment(raw,hip_track,hips,heading,47,78,"Female1Flight")
	var touchdown := clip_segment(raw,hip_track,hips,heading,78,93,"Female1Touchdown")
	node.free()
	if flight.get_track_count()!=16 or touchdown.get_track_count()!=16:
		quit(1)
		return
	var ok := ResourceSaver.save(flight,args[1].path_join("Female1Flight.res"))==OK
	ok = ok and ResourceSaver.save(touchdown,args[1].path_join("Female1Touchdown.res"))==OK
	quit(int(not ok))

func clip_segment(raw: Animation, hip_track: int, hips: Vector3, heading: Quaternion,
		first: int, last: int, clip_name: String) -> Animation:
	var clip := Animation.new()
	clip.resource_name = "ACCAD Female 1 C20 — "+clip_name
	clip.resource_scene_unique_id = "Animation_"+clip_name
	clip.length = (last-first)/60.
	clip.step = 1./60.
	for i in raw.get_track_count():
		var kind := raw.track_get_type(i)
		var path := raw.track_get_path(i)
		if kind!=Animation.TYPE_ROTATION_3D and (kind!=Animation.TYPE_POSITION_3D or path.get_subname(0)!=&"Pelvis"):
			continue
		var track := clip.add_track(kind)
		clip.track_set_path(track,path)
		for frame in range(first,last+1):
			var sample_time := frame/60.
			var time := (frame-first)/60.
			if kind==Animation.TYPE_POSITION_3D:
				# The capsule supplies both ballistic height and translation.
				clip.position_track_insert_key(track,time,hips)
			else:
				var q := raw.rotation_track_interpolate(i,sample_time)
				if i==hip_track:
					q = heading.inverse()*q
				clip.rotation_track_insert_key(track,time,q.normalized())
	return clip
