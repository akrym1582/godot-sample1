extends "res://tools/single_humanoid/reel.gd"
## Developer-only neutral portrait in the same dressed Traveler path as gameplay.
const MOUTH := Vector3(.010897,1.550324,.090909)
const FORWARD := Vector3(.13757,-.00139,.99049)
const HINGE_AXIS := Vector3(.99044,-.01003,-.13757)

class PackedPortraitTraveler extends Candidate:
	func load_body(near_lod: bool) -> Node3D:
		var name_on_disk := "Traveler.scn" if near_lod else "TravelFar.scn"
		var packed := ResourceLoader.load(folder.path_join(name_on_disk)) as PackedScene
		return packed.instantiate() if packed else null

func run() -> void:
	var folder := ""
	var output := ""
	var baseline := false
	var packed := false
	var full_figure := false
	var face_study := false
	var lighting := "game"
	var light_matrix := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rig-dir="): folder = arg.trim_prefix("--rig-dir=")
		if arg.begins_with("--stills="): output = arg.trim_prefix("--stills=")
		if arg=="--reference": baseline = true
		if arg=="--packed": packed = true
		if arg=="--full-figure": full_figure = true
		if arg=="--face-study": face_study = true
		if arg.begins_with("--portrait-light="): lighting = arg.trim_prefix("--portrait-light=")
		if arg=="--light-matrix": light_matrix = true
	var world := stage()
	if lighting!="game":
		var environment: Environment = world.get_child(0).environment
		environment.ambient_light_color = Color(0.88,0.88,0.88)
		environment.ambient_light_energy = .97 if lighting=="soft" else .68
		var key := world.get_child(1) as DirectionalLight3D
		key.shadow_enabled = false
		key.light_energy = .26 if lighting=="soft" else .65
		key.rotation_degrees = Vector3(-25.,-14.,0.)
	var actor := PackedPortraitTraveler.new() if packed else Candidate.new()
	actor.folder = folder
	world.add_child(actor)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	camera.near = .01
	camera.fov = 24
	var id := actor.rig.find_bone("Jaw")
	if folder.is_empty() or not actor.coat or not actor.tube or (id<0 and not baseline):
		push_error("Pass --wafuku and a generated --rig-dir. Use --reference for #37.")
		quit(1)
		return
	if packed and actor.rig.get_bone_count()!=91:
		push_error("Packed portrait requires the standard 91-bone Traveler.")
		quit(1)
		return
	actor.rig.reset_bone_poses()
	for tick in 5:
		cloth(actor,1./60.)
	var axis := actor.rig.get_bone_global_rest(id).basis.inverse()*HINGE_AXIS if id>=0 else Vector3.RIGHT
	var rest := actor.rig.get_bone_rest(id).basis.get_rotation_quaternion() if id>=0 else Quaternion.IDENTITY
	var still := not output.is_empty()
	if still:
		DirAccess.make_dir_recursive_absolute(output)
	for lod in ["near","far"]:
		actor.update_detail(2.6 if lod=="near" else 5.)
		if lighting=="matte":
			for index in [2,3]:
				var mesh := actor.meshes[index] as MeshInstance3D
				var material := (mesh.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
				material.vertex_color_use_as_albedo = false
				material.albedo_color = Color(.64,.62,.60)
				material.roughness = 1.
				material.metallic_specular = 0.
				mesh.material_override = material
		var views := ["portrait","detail","angle"]
		if full_figure:
			views.append("full")
		if face_study:
			views = ["portrait","three-quarter","profile","full","blink","jaw"]
			if light_matrix: views = ["portrait","three-quarter","full"]
		for view in views:
			var aim := MOUTH + Vector3.UP*(.024 if view=="portrait" else -.005)
			var offset := FORWARD.rotated(Vector3.UP,.65 if view=="angle" else 0.)
			var distance := .91 if view=="portrait" else .193
			if face_study:
				aim = MOUTH + Vector3.UP*.025
				distance = .91
				if view=="three-quarter": offset = FORWARD.rotated(Vector3.UP,.65)
				if view=="profile": offset = FORWARD.rotated(Vector3.UP,PI*.5)
				if view=="blink" or view=="jaw": distance = .69
			if view=="full":
				aim = Vector3.UP * .89
				offset = FORWARD.rotated(Vector3.UP, .36)
				distance = 4.8 if lod=="far" else 2.7
			camera.fov = 37. if view=="full" else 24.
			camera.position = aim + offset * distance
			camera.look_at(aim)
			var poses := [0.,3.,7.,0.] if not baseline else [0.]
			if face_study: poses = [7. if view=="jaw" else 0.]
			for frame in (poses.size() if still else 48):
				var angle := float(poses[frame]) if still else 7.*pow(sin(PI*frame/47.),2.)
				if id>=0:
					actor.rig.set_bone_pose_rotation(id,rest*Quaternion(axis.normalized(),deg_to_rad(angle)))
				var blink := 0. if still else 1.-smoothstep(0.,3.,absf(frame-35.))
				if face_study and view=="blink": blink = 1.
				actor.meshes[3].set_blend_shape_value(0,blink)
				await process_frame
				await RenderingServer.frame_post_draw
				if still:
					var path := output.path_join("%s-%s-%d.png" % [lod,view,frame])
					if root.get_texture().get_image().save_png(path)!=OK:
						quit(1)
						return
	quit()
