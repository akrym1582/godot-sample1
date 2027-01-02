extends SubViewportContainer

const WristProfile := preload("res://avatar/wrist_profile.gd")
const Hero := preload("res://avatar/humanoid_traveler.gd")
const ANGLES := [.48,0.,PI*.5,PI]
var actor: Hero
var initial_registration := {}
var camera: Camera3D
var space := Node3D.new()
var clip: Animation
var clock := 0.
var playing := true
var looping := false
var rate := 1.
var angle := 0
var near_view := true
var bindings: Array[int] = []
var prior_heading := Vector3.ZERO
var jump_hands := false
var passive_wrists := false
var wrist_profile: WristProfile

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var target := SubViewport.new()
	target.own_world_3d = true
	target.transparent_bg = false
	target.handle_input_locally = false
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(target)
	target.add_child(space)

	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("263944")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("c6dcdf")
	world.environment.ambient_light_energy = .75
	space.add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50,-30,0)
	key.light_energy = 1.28
	key.shadow_enabled = true
	space.add_child(key)
	var floor_mesh := MeshInstance3D.new()
	var ground := PlaneMesh.new()
	ground.size = Vector2(32,32)
	floor_mesh.mesh = ground
	var floor_color := StandardMaterial3D.new()
	floor_color.albedo_color = Color("788c84")
	floor_mesh.material_override = floor_color
	floor_mesh.position.y = -.018
	space.add_child(floor_mesh)

	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.35
	space.add_child(camera)
	camera.make_current()
	load_model(initial_registration)

func load_model(registration: Dictionary) -> void:
	var next := Hero.new()
	next.registration = registration
	space.add_child(next)
	if not next.rig:
		next.queue_free()
		return
	if actor:
		space.remove_child(actor)
		actor.queue_free()
	actor = next
	wrist_profile=WristProfile.new(actor.motion.pose_space,actor.motion.ids)
	update_view()

func update_view() -> void:
	var radius := 3.0 if near_view else 4.8
	var aim := Vector3.UP*.98
	camera.position = aim+Vector3(sin(ANGLES[angle])*radius,.43,cos(ANGLES[angle])*radius)
	camera.look_at(aim)
	actor.update_detail(radius)

func select(next: Animation, at: float, cycle: bool, lift: float, relax_wrists := false, passive := false) -> void:
	clip = next
	jump_hands = relax_wrists
	passive_wrists=passive
	clock = clampf(at,0.,clip.length)
	looping = cycle
	playing = true
	actor.rig.reset_bone_poses()
	actor.fit_mount()
	actor.position.y = lift
	actor.tube.pos.clear()
	actor.coat.pos.clear()
	actor.motion.springs.clear()
	prior_heading = Vector3.ZERO
	bindings.clear()
	for track in clip.get_track_count():
		var name := String(clip.track_get_path(track).get_subname(0))
		bindings.append(actor.motion.ids.get(name,-1))
	draw_pose(1./60.)

func _physics_process(delta: float) -> void:
	if not clip or not playing:
		return
	clock += delta*rate
	if clock>=clip.length:
		if looping:
			clock = fposmod(clock,clip.length)
		else:
			clock = clip.length
			playing = false
	draw_pose(delta)

func sample_joints() -> void:
	var pose = actor.motion.pose_space
	for track in bindings.size():
		var bone := bindings[track]
		if bone<0:
			continue
		var kind := clip.track_get_type(track)
		if kind==Animation.TYPE_ROTATION_3D:
			pose.set_bone_pose_rotation(bone,clip.rotation_track_interpolate(track,clock).normalized())
		elif kind==Animation.TYPE_POSITION_3D and bone==actor.motion.ids.Pelvis:
			var hips := clip.position_track_interpolate(track,clock)
			var rest: Vector3 = pose.get_bone_rest(bone).origin
			pose.set_bone_pose_position(bone,Vector3(rest.x,hips.y,rest.z))
	if jump_hands and actor.motion.jump_wrists:
		var phase := clock / clip.length
		var weight := smoothstep(0.,.16,phase)*(1.-smoothstep(.80,1.,phase))
		for side in ["L","R"]: actor.motion.jump_wrists.relax(side,weight)
	if passive_wrists:
		for side in ["L","R"]: wrist_profile.relax(side)
	actor.rig.force_update_all_bone_transforms()

func draw_pose(dt: float) -> void:
	sample_joints()
	var pose = actor.motion.pose_space
	# Keep the costume solvers on the keyed pose. No player capsule, foot
	# placement or gameplay forces are running in this comparison viewport.
	var heading: Vector3 = pose.get_bone_global_pose(actor.motion.ids.Head).basis.z
	var turn := prior_heading.cross(heading)/maxf(dt,.001) if prior_heading!=Vector3.ZERO else Vector3.ZERO
	prior_heading = heading
	var hair: Vector3 = actor.motion.follow("Ponytail",(turn*.08).limit_length(.24),20.,.64,dt)
	actor.motion.rotate("Ponytail",hair.x,hair.y,hair.z)
	actor.motion.rotate("TailTip",hair.x*.67,0.,hair.z*.74)
	actor.blink(dt)
	actor.tube.step(actor.motion,dt)
	actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,dt)
