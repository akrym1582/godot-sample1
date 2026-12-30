extends "res://tests/secondary.gd"

# One input schedule in physical ticks for the headless test and the movie.
func steer(t: int, hud: Control, origin: Vector2) -> void:
	match t:
		10,95,202: touch(origin+Vector2.RIGHT*65,true,1)
		58,222: touch(hud.dash_center(),true,2)
		86,249:
			touch(origin,false,1)
			touch(hud.dash_center(),false,2)
		114: drag(origin+Vector2.LEFT*65,1)
		146: touch(hud.dash_center(),true,2)
		179: touch(hud.dash_center(),false,2)
		195,308: touch(origin,false,1)
		258: touch(origin+Vector2.LEFT*65,true,1)
		286: drag(origin+Vector2.UP*65,1)

var recorded := 0

func record() -> void:
	var path := "res://build/pivots/%04d.png"%recorded
	if root.get_texture().get_image().save_png(path)!=OK:
		push_error("Cannot record "+path)
		quit(1)
	recorded += 1

# heights(true) records skinned boot vertices within 4 mm of the
# terrain in world coordinates. Split persistent patches (four ticks)
# from the first and final pairs, without discarding either edge.
var patches: Array[Dictionary] = []
var samples := {}

func measure(t: int) -> void:
	patches.append(previous)
	if patches.size()<4:
		return
	var tick := t-1
	for i in patches[2]:
		if not patches[1].has(i):
			continue
		var d: float = patches[2][i].distance_to(patches[1][i])*1000.
		var kind := "release" if not patches[3].has(i) else ("strike" if not patches[0].has(i) else "support")
		collect("all",d)
		collect(kind,d)
		if tick<=85:
			collect("launch",d)
			collect("launch "+kind,d)
		if (tick>=58 and tick<=85) or (tick>=146 and tick<=178) or (tick>=222 and tick<=248):
			collect("dash",d)
			collect("dash "+kind,d)
	patches.pop_front()

func collect(label: String, d: float) -> void:
	if not samples.has(label):
		samples[label] = []
	samples[label].append(d)

func report() -> void:
	for key in samples:
		var data: Array = samples[key]
		data.sort()
		print("Patch ",key," n=",data.size()," p95 mm=",data[int(.95*data.size())]," max=",data[-1])

	# Keep ample samples, so lifting both feet cannot improve the result.
	for key in ["launch","dash support","support","release","strike"]:
		check(samples.has(key) and samples[key].size()>=50,"world contact samples "+key)
	if not failed:
		check(samples.launch[int(.95*samples.launch.size())]<50.,"start and dash contact p95")
		check(samples["dash support"][int(.95*samples["dash support"].size())]<5.,"planted sprint p95")
		check(samples.support[int(.95*samples.support.size())]<60. and samples.all[-1]<125.,"bounded world slip")

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(12)
	actor = current_scene.model
	var hud := current_scene.controls as Control
	var center: Vector2 = hud.center()
	var movie := "--movie" in OS.get_cmdline_user_args()
	if movie:
		current_scene.change_distance(-200)
		current_scene.arm.position.y = 1.11
		current_scene.arm.rotation.x = -.08
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/pivots"))
	await frames(10)
	if movie:
		RenderingServer.frame_post_draw.connect(record)
	cache_boots()
	var rows := edges()
	var previous_pose := {}
	var peak := {}
	var support := true
	var clear := true
	for t in 364:
		steer(t,hud,center)
		await physics_frame
		for key in ["FootR","FootL","Pelvis","Spine","TailTip","CuffL","CuffR","HemL"]:
			var pose := actor.rig.get_bone_global_pose(actor.rig.find_bone(key))
			if previous_pose.has(key):
				var last: Transform3D = previous_pose[key]
				var delta := last.origin.distance_to(pose.origin)
				var turn := last.basis.get_rotation_quaternion().angle_to(pose.basis.get_rotation_quaternion())
				if key in ["FootL","FootR"] and t in [95,202,258]:
					peak["restart"] = maxf(delta,peak.get("restart",0.))
				if delta>peak.get(key,0.):
					peak[key] = delta
					peak[key+"At"] = t
				peak[key+"Angle"] = maxf(turn,peak.get(key+"Angle",0.))
			previous_pose[key] = pose
		var h := heights(true)
		measure(t)
		if minf(h.x,h.y)<-.006 or (actor.motion.run==0. and minf(h.x,h.y)>.009):
			print("unsupported ",t," ",h)
			support = false
		if not clearance(rows):
			print("penetration ",t)
			clear = false
		if t in [85,86,94,95,113,114,130,178,179,201,202,248,249,257,258,307,308,330]:
			print("sample ",t," ",current_scene.player.position," ",h," ",actor.motion.state)
	if movie:
		RenderingServer.frame_post_draw.disconnect(record)
		print("Recorded ",recorded)
	report()
	print("Peak ",peak)
	# Rig-local displacements in metres per 60 Hz tick. Measure the
	# handover separately from the fast swing of a fully extended run.
	check(peak.restart<.065,"no ankle snap at interrupted stop")
	check(maxf(peak.FootL,peak.FootR)<.23,"bounded dash swing")
	check(peak.Pelvis<.06,"continuous weight transfer")
	check(maxf(peak.CuffL,peak.CuffR)<.13 and peak.HemLAngle<.5,"bounded sleeve and hem speed")
	check(support,"support through short stops and turns")
	check(clear,"sleeve and hem on interrupted steps")
	quit(1 if failed else 0)
