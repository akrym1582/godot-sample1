extends SceneTree
## Store only the ACCAD animation tracks used by the existing pose sampler.
const Developer := preload("res://tools/single_humanoid/single_traveler.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(1)
		return
	var node := Developer.read_body(args[0])
	var player := node.get_node("AnimationPlayer") as AnimationPlayer
	var raw := player.get_animation("ACCADWalkWrist")
	var clip := Animation.new()
	clip.resource_name = "ACCAD Female 1 B03 Walk1 — IslandLife"
	clip.resource_scene_unique_id = "Animation_Female1Walk"
	clip.length = 76./60.
	clip.step = 1./60.
	clip.loop_mode = Animation.LOOP_LINEAR
	var hip_track := -1
	var position_track := -1
	for i in raw.get_track_count():
		if raw.track_get_path(i).get_subname(0)!=&"Pelvis":
			continue
		if raw.track_get_type(i)==Animation.TYPE_ROTATION_3D:
			hip_track = i
		elif raw.track_get_type(i)==Animation.TYPE_POSITION_3D:
			position_track = i
	if hip_track<0 or position_track<0:
		node.free()
		quit(1)
		return
	var heading := Quaternion(Vector3.UP,raw.rotation_track_interpolate(hip_track,0.).get_euler().y)
	var skeleton := node.find_child("Skeleton3D",true,false) as Skeleton3D
	var pelvis_base := skeleton.get_bone_rest(skeleton.find_bone("Pelvis")).origin
	var average_height := 0.
	for tick in 76:
		average_height += raw.position_track_interpolate(position_track,tick/60.).y/76.
	for i in raw.get_track_count():
		var kind := raw.track_get_type(i)
		var path := raw.track_get_path(i)
		if kind!=Animation.TYPE_ROTATION_3D and (kind!=Animation.TYPE_POSITION_3D or path.get_subname(0)!=&"Pelvis"):
			continue
		var track := clip.add_track(kind)
		clip.track_set_path(track,path)
		for tick in 77:
			var time := float(tick)/60.
			# Close the measured cycle with a short smooth blend to its heel strike.
			var seam := smoothstep(68./60.,clip.length,time)
			if kind==Animation.TYPE_POSITION_3D:
				var p := raw.position_track_interpolate(i,time).lerp(raw.position_track_interpolate(i,0.),seam)
				var offset := heading.inverse()*(p-pelvis_base)
				# The planted foot solver already supplies the remaining reach descent.
				p = Vector3(pelvis_base.x+.75*offset.x,lerpf(average_height,p.y,.38),pelvis_base.z)
				clip.position_track_insert_key(track,time,p)
			else:
				var q := raw.rotation_track_interpolate(i,time).slerp(raw.rotation_track_interpolate(i,0.),seam)
				if i==hip_track:
					q = heading.inverse()*q
				clip.rotation_track_insert_key(track,time,q.normalized())
	node.free()
	if clip.get_track_count()!=16:
		push_error("Expected 16 ACCAD locomotion channels")
		quit(1)
		return
	quit(int(ResourceSaver.save(clip,args[1])!=OK))
