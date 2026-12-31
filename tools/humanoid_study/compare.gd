extends SceneTree
## A/B samples on the same assets. Only this developer script drives imported motions.
const Bridge := preload("res://tools/humanoid_study/rig_bridge.gd")
const Traveler := preload("res://avatar/traveler.gd")
var a: Traveler
var b: Traveler
var bridge: Bridge
var anim_a := AnimationLibrary.new()
var anim_b := AnimationLibrary.new()
var selection := PackedStringArray()
var camera: Camera3D
var label: Label
var second: Label
var preview_index := 0
var elapsed := 0.
var far := false
var sequence := false
var screen_dt := 1./60.
var max_drift := 0.
var max_cloth := 0.
var max_skin := 0.
var floor_ankle := INF
var hip_low := INF
var hip_high := -INF
var arm_gap := INF
var printed := false
var world_view := false

func _initialize() -> void:
	start.call_deferred()

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func parse(path: String, is_canonical: bool) -> AnimationLibrary:
	var scene := Bridge.open_glb(path)
	if scene==null:
		return null
	var rig := scene.find_child("Skeleton3D",true,false) as Skeleton3D
	var player := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if rig==null or player==null or rig.get_bone_count()!=(81 if is_canonical else 80):
		scene.free()
		return null
	if is_canonical and not bridge.index_bones(a.rig,rig):
		scene.free()
		return null
	var library := AnimationLibrary.new()
	for name in player.get_animation_list():
		library.add_animation(name,player.get_animation(name))
	scene.free()
	return library

func start() -> void:
	var folder := ""
	var originals := PackedStringArray()
	var maps := ""
	var external_only := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--canonical-dir="):
			folder = arg.trim_prefix("--canonical-dir=")
		elif arg.begins_with("--clip="):
			originals.append(arg.trim_prefix("--clip="))
		elif arg.begins_with("--maps="):
			maps = arg.trim_prefix("--maps=")
		elif arg=="--capture":
			sequence = true
		elif arg=="--external-only":
			external_only = true
		elif arg=="--world":
			world_view = true
	if folder.is_empty():
		fail("Supply --canonical-dir from prepare.py.")
		return
	var stage := Node3D.new()
	root.add_child(stage)
	if world_view:
		stage.add_child(preload("res://main.tscn").instantiate())
		var main := stage.get_child(0)
		main.set_physics_process(false)
		main.set_process(false)
		a = main.model
		a.position.x = -.9
	else:
		a = Traveler.new()
		a.position.x = -.9
		stage.add_child(a)
	b = Traveler.new()
	b.position = a.global_position if DisplayServer.get_name()=="headless" else a.global_position+Vector3.RIGHT*1.8
	stage.add_child(b)
	bridge = Bridge.new()
	if not bridge.install(b,folder.path_join("TravelFar.glb")):
		fail("Invalid canonical low-detail rig")
		return
	var near_scene := Bridge.open_glb(folder.path_join("Traveler.glb"))
	if near_scene==null or not bridge.index_bones(a.rig,near_scene.find_child("Skeleton3D",true,false)):
		fail("Invalid canonical high-detail rig")
		return
	near_scene.free()

	var profile := SkeletonProfileHumanoid.new()
	for variant: bool in [false,true]:
		var map := bridge.bone_map(variant)
		var missing := PackedStringArray()
		for i in profile.bone_size:
			var semantic := profile.get_bone_name(i)
			if map.get_skeleton_bone_name(semantic).is_empty():
				missing.append(semantic)
		print("Mapping ", "B" if variant else "A"," ",profile.bone_size-missing.size(),"/",profile.bone_size,
				" missing ",missing)
		if not maps.is_empty():
			if ResourceSaver.save(map,maps.path_join("CanonicalMap.tres" if variant else "LegacyMap.tres"))!=OK:
				fail("Cannot save requested BoneMap")
				return
	originals.insert(0,"res://avatar/Actions.glb")
	for source in originals:
		var old := parse(source,false)
		var new := parse(folder.path_join(source.get_file()),true)
		if not old or not new or old.get_animation_list()!=new.get_animation_list():
			fail("Different clips for "+source)
			return
		for name in old.get_animation_list():
			var clip_a := old.get_animation(name)
			var clip_b := new.get_animation(name)
			if not equal_tracks(clip_a,clip_b):
				fail("Different local track values or names for "+name)
				return
			print("PASS matching channels ",name," ",clip_a.get_track_count())
			if source.begins_with("res://avatar/") and (external_only or name not in ["Walk","Run"]):
				continue
			anim_a.add_animation(name,clip_a)
			anim_b.add_animation(name,clip_b)
			selection.append(name)
	if selection.is_empty():
		fail("No clips selected.")
		return
	if DisplayServer.get_name()=="headless":
		for lod in [false,true]:
			far = lod
			for i in selection.size():
				preview_index = i
				for t in [0.,.25,.5,.75,1.]:
					if not evaluate(t*anim_a.get_animation(selection[i]).length):
						return
		print("PASS A/B poses, skin and cloth, maxima ",max_drift," ",max_skin," ",max_cloth)
		quit()
		return
	build_view(stage)
	root.window_input.connect(on_input)
	physics_frame.connect(tick)

func equal_tracks(a_clip: Animation, b_clip: Animation) -> bool:
	if a_clip.get_track_count()!=b_clip.get_track_count() or not is_equal_approx(a_clip.length,b_clip.length):
		return false
	for i in a_clip.get_track_count():
		var a_name := String(a_clip.track_get_path(i).get_subname(0))
		var target := bridge.canonical_name(a_name)
		var kind := a_clip.track_get_type(i)
		var found := false
		for j in b_clip.get_track_count():
			if b_clip.track_get_type(j)!=kind or b_clip.track_get_path(j).get_subname(0)!=target:
				continue
			found = true
			if a_clip.track_get_key_count(i)!=b_clip.track_get_key_count(j):
				return false
			for k in a_clip.track_get_key_count(i):
				if not is_equal_approx(a_clip.track_get_key_time(i,k),b_clip.track_get_key_time(j,k)):
					return false
				var v: Variant = a_clip.track_get_key_value(i,k)
				var w: Variant = b_clip.track_get_key_value(j,k)
				if not v.is_equal_approx(w) and not (kind==Animation.TYPE_ROTATION_3D and v.is_equal_approx(-w)):
					return false
			break
		if not found:
			return false
	return true

func build_view(stage: Node3D) -> void:
	if not world_view:
		var environment := WorldEnvironment.new()
		environment.environment = Environment.new()
		environment.environment.background_mode = Environment.BG_COLOR
		environment.environment.background_color = Color("27394c")
		environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.environment.ambient_light_color = Color("c7ddeb")
		environment.environment.ambient_light_energy = .8
		stage.add_child(environment)
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = Vector3(-55,-24,0)
		lamp.light_energy = 1.3
		lamp.shadow_enabled = true
		stage.add_child(lamp)
		var plane := MeshInstance3D.new()
		plane.mesh = PlaneMesh.new()
		plane.mesh.size = Vector2(20,20)
		plane.material_override = StandardMaterial3D.new()
		plane.material_override.albedo_color = Color("677d80")
		stage.add_child(plane)
	camera = Camera3D.new()
	camera.fov = 46.
	stage.add_child(camera)
	camera.make_current()
	var overlay := CanvasLayer.new()
	overlay.layer = 10
	stage.add_child(overlay)
	label = Label.new()
	label.position = Vector2(18,14)
	label.add_theme_font_size_override("font_size",22)
	overlay.add_child(label)
	second = Label.new()
	second.position = Vector2(18,475)
	second.add_theme_font_size_override("font_size",18)
	overlay.add_child(second)

func on_input(event: InputEvent) -> void:
	if sequence or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_LEFT: preview_index = posmod(preview_index-1,selection.size())
		KEY_RIGHT: preview_index = posmod(preview_index+1,selection.size())
		KEY_L: far = not far
		KEY_ESCAPE:
			quit()
			return
		_: return
	reset_clip()

func sample(skeleton: Skeleton3D, clip: Animation, time: float) -> void:
	for i in clip.get_track_count():
		var id := skeleton.find_bone(clip.track_get_path(i).get_subname(0))
		if id<0:
			continue
		if clip.track_get_type(i)==Animation.TYPE_ROTATION_3D:
			skeleton.set_bone_pose_rotation(id,clip.rotation_track_interpolate(i,time).normalized())
		elif clip.track_get_type(i)==Animation.TYPE_POSITION_3D:
			skeleton.set_bone_pose_position(id,clip.position_track_interpolate(i,time))

func reset_clip() -> void:
	elapsed = 0.
	printed = false
	floor_ankle = INF
	hip_low = INF
	hip_high = -INF
	arm_gap = INF
	if a.coat: a.coat.pos.clear()
	if b.coat: b.coat.pos.clear()

func solve(actor: Traveler) -> void:
	actor.rig.force_update_all_bone_transforms()
	if actor.tube:
		actor.tube.step(actor.motion,screen_dt,0.)
	if actor.coat:
		actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,screen_dt)

func evaluate(at: float) -> bool:
	var name := selection[preview_index]
	var yaw := 0.
	if name.begins_with("ACCADWalk") or name.begins_with("ACCADRun"):
		# Align the camera-relative heading of both actors to the first sample.
		var clip := anim_a.get_animation(name)
		var hip := clip.find_track(NodePath("Skeleton3D:Pelvis"),Animation.TYPE_ROTATION_3D)
		if hip<0:
			for i in clip.get_track_count():
				if clip.track_get_type(i)==Animation.TYPE_ROTATION_3D and clip.track_get_path(i).get_subname(0)=="Pelvis":
					hip = i
					break
		if hip>=0:
			var front := clip.rotation_track_interpolate(hip,0.)*Vector3.BACK
			yaw = -atan2(front.x,front.z)
	a.rotation.y = yaw
	b.rotation.y = yaw
	for actor: Traveler in [a,b]:
		actor.update_detail(4.8 if far else 3.)
		actor.motion.update(screen_dt,0.,0.,true,Vector3.UP,0.)
		actor.meshes[3].set_blend_shape_value(0,clampf(1.-absf(elapsed-.22)*16.,0.,1.))
	sample(a.rig,anim_a.get_animation(name),at)
	bridge.sync()
	sample(bridge.canonical,anim_b.get_animation(name),at)
	# Bridge the canonical animation sample back into the legacy cloth/control
	# skeleton; keep extra joints on that controller and preserve bind IDs.
	for i in bridge.ids.size():
		var id := bridge.ids[i]
		b.rig.set_bone_pose_position(i,bridge.canonical.get_bone_pose_position(id))
		b.rig.set_bone_pose_rotation(i,bridge.canonical.get_bone_pose_rotation(id))
	solve(a)
	solve(b)
	bridge.sync()
	max_drift = maxf(max_drift,bridge.max_pose_difference())
	max_skin = maxf(max_skin,bridge.max_skin_difference())
	for i in a.rig.get_bone_count():
		var one: Transform3D = a.rig.get_bone_global_pose(i)
		var two: Transform3D = bridge.canonical.get_bone_global_pose(bridge.ids[i])
		max_drift = maxf(max_drift,one.origin.distance_to(two.origin))
		for j in 3:
			max_drift = maxf(max_drift,one.basis[j].distance_to(two.basis[j]))
	if a.coat and b.coat:
		for i in a.coat.pos.size():
			max_cloth = maxf(max_cloth,a.coat.pos[i].distance_to(b.coat.pos[i]))
	for side in ["L","R"]:
		var ankle: Vector3 = a.rig.get_bone_global_pose(a.rig.find_bone("Foot"+side)).origin
		floor_ankle = minf(floor_ankle,ankle.y)
		var elbow: Vector3 = a.rig.get_bone_global_pose(a.rig.find_bone("Elbow"+side)).origin
		var hand: Vector3 = a.rig.get_bone_global_pose(a.rig.find_bone("Hand"+side)).origin
		if a.coat:
			var start := 0 if side=="L" else int(a.coat.COUNT)
			for k in range(start+int(a.coat.W),start+int(a.coat.COUNT)):
				var p: Vector3 = a.coat.pos[k]
				if not p.is_finite():
					fail("Non-finite sleeve solver")
					return false
				arm_gap = minf(arm_gap,p.distance_to(Geometry3D.get_closest_point_to_segment(p,elbow,hand)))
	var hip: Vector3 = a.rig.get_bone_global_pose(a.rig.find_bone("Pelvis")).origin
	hip_low = minf(hip_low,hip.y)
	hip_high = maxf(hip_high,hip.y)
	if max_drift>.00005 or max_skin>.00005 or (DisplayServer.get_name()=="headless" and max_cloth>.00005):
		fail("A/B parity error: %s / %s" % [max_drift,max_cloth])
		return false
	return true

func tick() -> void:
	var name := selection[preview_index]
	var length := anim_a.get_animation(name).length
	if elapsed>length+.4:
		if sequence and not far:
			far = true
		else:
			far = false if sequence else far
			if sequence and preview_index+1==selection.size():
				quit()
				return
			if sequence:
				preview_index += 1
		reset_clip()
		name = selection[preview_index]
		length = anim_a.get_animation(name).length
	var time := minf(elapsed,length)
	if not evaluate(time):
		return
	if not printed and elapsed>=length:
		printed = true
		print("A/B ",name," far=",far," ankle_min=",floor_ankle," pelvis=",Vector2(hip_low,hip_high),
			" arm_axis_gap=",arm_gap," pose_error=",max_drift," sleeve_error=",max_cloth)
	var aim := (a.global_position+b.global_position)*.5+Vector3.UP*.98
	camera.position = aim+Vector3(0,.28,5.55 if far else 3.65)
	camera.look_at(aim)
	label.text = "%s   %s\nA  Existing rig + BoneMap          B  Canonical names + Root" % [name,"Far LOD" if far else "Near LOD"]
	second.text = "ACCAD / The Ohio State University   CC BY 3.0   /   Retargeted to Traveler" if name.begins_with("ACCAD") else ""
	elapsed += screen_dt
