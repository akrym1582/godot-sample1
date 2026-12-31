extends SceneTree
const Traveler := preload("res://avatar/traveler.gd")
const Candidate := preload("res://tools/single_humanoid/single_traveler.gd")
const Bridge := preload("res://tools/humanoid_study/rig_bridge.gd")
const JOINTS := ["Chest","UpperChest","Neck","LeftShoulder","RightShoulder","LeftToes","RightToes","LeftEye","RightEye"]
var comparison := true
var failed := false

func _initialize() -> void:
	run.call_deferred()

func library(path: String) -> AnimationLibrary:
	var scene := Bridge.open_glb(path)
	if not scene:
		return null
	var player := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var result := player.get_animation_library(&"") if player else null
	scene.free()
	return result

func sample(actor: Traveler, clip: Animation, at: float) -> void:
	for i in clip.get_track_count():
		var name := clip.track_get_path(i).get_subname(0)
		var id := actor.rig.find_bone(name)
		if id<0:
			push_error("Missing source joint "+name)
			failed = true
			return
		if clip.track_get_type(i)==Animation.TYPE_ROTATION_3D:
			actor.rig.set_bone_pose_rotation(id,clip.rotation_track_interpolate(i,at))
		elif clip.track_get_type(i)==Animation.TYPE_POSITION_3D:
			actor.rig.set_bone_pose_position(id,clip.position_track_interpolate(i,at))
	actor.rig.force_update_all_bone_transforms()

func stage() -> Node3D:
	var root3 := Node3D.new()
	root.add_child(root3)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("253949")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("bdd3e8")
	env.environment.ambient_light_energy = .78
	root3.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-48,-30,0)
	root3.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(18,18)
	floor_mesh.material_override = StandardMaterial3D.new()
	floor_mesh.material_override.albedo_color = Color("6b827f")
	root3.add_child(floor_mesh)
	return root3

func cloth(actor: Traveler, dt: float) -> void:
	if actor.tube: actor.tube.step(actor.motion,dt,0.)
	if actor.coat: actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,dt)

func run() -> void:
	var folder := ""
	var clips := PackedStringArray()
	var joints := false
	var before_folder := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rig-dir="): folder = arg.trim_prefix("--rig-dir=")
		if arg.begins_with("--clip="): clips.append(arg.trim_prefix("--clip="))
		if arg.begins_with("--before-wrist-dir="): before_folder = arg.trim_prefix("--before-wrist-dir=")
		if arg=="--joints": joints = true
		if arg=="--no-baseline": comparison = false
	if folder.is_empty():
		push_error("Supply --rig-dir and optional --clip Original.glb paths")
		quit(1)
		return
	var root3 := stage()
	var a := Traveler.new()
	var b := Candidate.new()
	b.folder = folder
	var screen := DisplayServer.get_name()!="headless"
	var separation := .87 if screen else 0.
	a.position.x = -separation
	b.position.x = separation
	root3.add_child(a)
	root3.add_child(b)
	var camera := Camera3D.new()
	camera.fov = 45
	root3.add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	root3.add_child(layer)
	var label := Label.new()
	label.position = Vector2(18,16)
	label.add_theme_font_size_override("font_size",22)
	label.add_theme_constant_override("outline_size",5)
	layer.add_child(label)
	var credits := Label.new()
	credits.position = Vector2(18,496)
	credits.add_theme_constant_override("outline_size",5)
	layer.add_child(credits)
	if comparison: clips.insert(0,"res://avatar/Actions.glb")
	var elapsed := 0.
	var dt := 1./Engine.physics_ticks_per_second
	var max_error := 0.
	for path in clips:
		var orig := library(path)
		var dest := library(folder.path_join(path.get_file()))
		if not orig or not dest or orig.get_animation_list()!=dest.get_animation_list():
			push_error("Missing corresponding AnimationLibrary "+path)
			quit(1)
			return
		for name in orig.get_animation_list():
			var ca := orig.get_animation(name)
			var cb := dest.get_animation(name)
			# Check raw rebasing for every old action before choosing camera cuts.
			for fraction in [0.,.18,.41,.62,.89,1.]:
				a.rig.reset_bone_poses()
				b.rig.reset_bone_poses()
				sample(a,ca,ca.length*fraction)
				sample(b,cb,cb.length*fraction)
				for old_id in a.rig.get_bone_count():
					var key := a.rig.get_bone_name(old_id)
					var from := a.rig.get_bone_global_pose(old_id)
					var to := b.motion.pose_space.get_bone_global_pose(b.motion.ids[key])
					max_error = maxf(max_error,from.origin.distance_to(to.origin))
					for axis in 3:
						max_error = maxf(max_error,from.basis[axis].distance_to(to.basis[axis]))
			print("PAIRED ",name," cumulative transform error ",max_error)
			if not screen or (path.begins_with("res://avatar/") and name not in ["Walk","Dash"]):
				continue
			var display_a := ca
			if not before_folder.is_empty():
				var raw_name := String(name).trim_suffix("Wrist")
				var raw_library := library(before_folder.path_join(raw_name+".glb"))
				if not raw_library or not raw_library.has_animation(raw_name):
					push_error("Missing uncalibrated clip "+raw_name)
					quit(1)
					return
				display_a = raw_library.get_animation(raw_name)
			for far in [false,true]:
				var distance := 5. if far else 3.6
				for actor: Traveler in [a,b]: actor.update_detail(distance)
				var aim := Vector3(0,.92,0)
				if not before_folder.is_empty():
					aim.y = 1.16
					distance = 2.85
				camera.position = aim+Vector3(.28,.38,distance)
				camera.look_at(aim)
				label.text = "%s  ·  %s LOD\nA  Legacy 80 bones       Single candidate 90 bones" % [name,"far" if far else "near"]
				if not before_folder.is_empty():
					label.text = "%s  ·  %s LOD\nOriginal wrist transfer                     Calibrated wrist transfer" % [name,"far" if far else "near"]
				credits.text = "ACCAD / The Ohio State University  CC BY 3.0  ·  adapted" if String(name).begins_with("ACCAD") else ("Kay Lousberg / KayKit  CC0  ·  adapted" if name=="Jump_Full_Short" else "")
				for tick in clampi(ceili(ca.length/dt),33,95):
					await physics_frame
					elapsed += dt
					var at := minf(ca.length,tick*dt)
					a.drive_body(dt,0.,0.,true,Vector3.UP,0.)
					b.drive_body(dt,0.,0.,true,Vector3.UP,0.)
					sample(a,display_a,at)
					sample(b,cb,at)
					cloth(a,dt)
					cloth(b,dt)
					var blink := maxf(0.,1.-absf(fmod(elapsed,2.4)-.6)*15.)
					a.meshes[3].set_blend_shape_value(0,blink)
					b.meshes[3].set_blend_shape_value(0,blink)
	if joints and screen:
		a.hide()
		b.position = Vector3.ZERO
		b.update_detail(2.6)
		credits.text = "Single-joint probes  ·  original clothing and hair solvers"
		for joint in JOINTS:
			var joint_id := b.rig.find_bone(joint)
			var look := b.rig.get_bone_global_rest(joint_id).origin
			look.y = clampf(look.y,.20,1.56)
			camera.position = look+Vector3(.40,.08,1.05 if joint.ends_with("Eye") else 1.8)
			camera.look_at(look)
			label.text = "%s  ·  %d° probe" % [joint,6 if joint.ends_with("Eye") else 10]
			b.rig.reset_bone_poses()
			b.active_joint = joint
			var angle := deg_to_rad(6. if joint.ends_with("Eye") else 10.)
			for tick in 26:
				await physics_frame
				b.joint_angle = sin(PI*tick/25.)*angle
				b.animate(dt,0.,0.,true,Vector3.UP,0.)
	quit(int(failed or max_error>.00015))
