extends Node3D

const Island = preload("res://island.gd")
const Traveler = preload("res://avatar/traveler.gd")
const HumanoidTraveler := preload("res://avatar/humanoid_traveler.gd")
var island := preload("res://island.tscn").instantiate() as Island
var player := CharacterBody3D.new()
var legacy_rig := not FileAccess.file_exists("res://panel/bag.json") and ("--legacy-rig" in OS.get_cmdline_user_args() or OS.has_feature("rig_preview"))
var model: Traveler = Traveler.new() if legacy_rig else HumanoidTraveler.new()
var walk_speed := 2.15 if legacy_rig else 1.35
var arm := SpringArm3D.new()
var controls := preload("res://controls.gd").new()
var distance := 4.55
var moving := false
var stride := preload("res://stride.gd").new()
var camera := Camera3D.new()
var boom := 4.55
var arm_ready := false
var ui := preload("res://safe_frame.gd").new()
var lab: Control

func _ready() -> void:
	if OS.has_feature("rig_preview"):
		model.free()
		model = load("res://preview/android_traveler.gd").new()
	add_child(island)
	add_child(player)
	player.floor_snap_length = 0.36
	player.floor_constant_speed = true
	var hit := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.height = 1.9
	shape.radius = 0.42
	hit.shape = shape
	hit.position.y = 0.95
	player.add_child(hit)
	player.add_child(model)
	if model.rig==null:
		set_process(false)
		set_physics_process(false)
		return
	player.add_child(arm)
	arm.position.y = 1.2
	arm.add_excluded_object(player.get_rid())
	arm.margin = 0.17
	var probe_shape := SphereShape3D.new()
	probe_shape.radius = .13
	arm.shape = probe_shape
	camera.fov = 54
	camera.position.z = boom
	arm.add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	controls.automatic = "--stride" in OS.get_cmdline_user_args()
	controls.cleared.connect(stop_stride)
	controls.lab_available = not legacy_rig
	controls.motion_lab_requested.connect(open_motion_lab)
	controls.mode_requested.connect(toggle_mode)
	ui.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.has_feature("rig_preview"):
		var title := Label.new()
		title.text = "Rig Preview  ·  %s  ·  %d bones" % [model.revision.left(12),model.rig.get_bone_count()]
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_constant_override("outline_size",5)
		title.add_theme_font_size_override("font_size",16)
		ui.add_child(title)
		title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		title.offset_top = -30.
		title.offset_bottom = -4.
		title.grow_horizontal = Control.GROW_DIRECTION_BOTH
		var skeletons := model.find_children("*","Skeleton3D",true,false)
		skeletons.erase(model.coat)
		skeletons.erase(model.tube)
		print("IslandLife preview ",model.revision," bones=",model.rig.get_bone_count()," human_skeletons=",skeletons.size())
		RenderingServer.frame_post_draw.connect(preview_frame)
	controls.orbit.connect(rotate_view)
	controls.zoom.connect(change_distance)
	controls.reset_requested.connect(home)
	controls.quality_requested.connect(func() -> void: quality(not controls.eco))
	quality(OS.has_feature("android") or "--eco" in OS.get_cmdline_user_args())
	controls.resized.connect(update_zoom)
	preload("res://notices.gd").install(ui)
	var panel := ui.get_node("Notices") as Control
	panel.visibility_changed.connect(func() -> void:
		controls.clear()
		controls.visible = not panel.visible)
	ui.reframed.connect(reset_contacts)
	get_viewport().size_changed.connect(reset_contacts)
	if OS.has_feature("avd"):
		RenderingServer.frame_post_draw.connect(probe)
	home()
	print("IslandLife ready")
	if OS.has_feature("avd"):
		await get_tree().create_timer(2.0).timeout
		print("IslandLife profile fps=",Engine.get_frames_per_second()," static_bytes=",OS.get_static_memory_usage()," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("IslandLife controls ",controls.size," ",DisplayServer.window_get_size())

func open_motion_lab() -> void:
	if lab or legacy_rig:
		return
	controls.clear()
	controls.hide()
	island.hide()
	player.hide()
	lab = load("res://motion_lab/lab.gd").new()
	lab.initial_registration = model.registration
	ui.get_parent().add_child(lab)
	lab.game.text = "Back to game"
	lab.game_requested.connect(close_motion_lab,CONNECT_DEFERRED)

func close_motion_lab() -> void:
	if not lab:
		return
	lab.hide()
	lab.queue_free()
	lab = null
	island.show()
	player.show()
	controls.clear()
	controls.show()

func reset_contacts() -> void:
	if OS.has_feature("avd"):
		print("IslandLife reset ",ui.position," ",ui.size," ",controls.fingers.size())
	controls.clear()
	update_zoom()

func toggle_mode() -> void:
	controls.automatic = not controls.automatic
	controls.clear()
	# A switch during flight cannot grant another impulse before landing.
	stride.air_used = not player.is_on_floor()

func stop_stride() -> void:
	stride.stop()
	player.velocity.x = 0.
	player.velocity.z = 0.

func home() -> void:
	stride.air_used = false
	controls.clear()
	player.position = island.get_node("Plaza").position
	player.velocity = Vector3.ZERO
	model.rotation.y = PI
	arm.rotation = Vector3(-0.125,0,0)
	distance = 4.55
	update_zoom()

func rotate_view(delta: Vector2) -> void:
	arm.rotation.y -= delta.x*0.006
	arm.rotation.x = clampf(arm.rotation.x-delta.y*0.005,-1.1,0.12)

func change_distance(delta: float) -> void:
	distance = clampf(distance+delta*0.016,2.7,9)
	update_zoom()

func update_zoom() -> void:
	arm.spring_length = distance*(1.2 if controls.size.y > controls.size.x else 1.0)
	model.update_detail(minf(arm.spring_length,boom))

func _process(delta: float) -> void:
	# Before the first physics tick the arm reports zero even in open space.
	if not arm_ready:
		return
	# Pull in immediately on hit, then ease back as the obstruction clears.
	var safe := minf(arm.spring_length,arm.get_hit_length())
	boom = minf(safe,lerpf(boom,safe,1.-exp(-12.*delta)))
	camera.position.z = boom
	model.update_detail(boom)

func _physics_process(delta: float) -> void:
	if lab:
		return
	arm_ready = true
	var direction := Vector3(controls.stick.x,0,controls.stick.y).rotated(Vector3.UP,arm.rotation.y)
	var grounded := player.is_on_floor()
	var launch: bool
	if controls.automatic:
		var planar := stride.steer(Vector2(player.velocity.x,player.velocity.z),
			Vector2(direction.x,direction.z),grounded,delta,walk_speed)
		player.velocity.x = planar.x
		player.velocity.z = planar.y
		# Consume every edge, including rejected third taps. Never queue one across landing.
		launch = stride.jump(controls.take_jump(delta,grounded),grounded)
	else:
		var speed := 8.0 if controls.dash_id >= 0 else walk_speed
		player.velocity.x = direction.x*speed
		player.velocity.z = direction.z*speed
		launch = controls.take_jump(delta,grounded)
	if launch:
		player.velocity.y = 7
		print("IslandLife jump")
	else:
		player.velocity.y -= 19*delta
	var before := player.position
	player.move_and_slide()
	if not island.navigable(player.position):
		player.position = Vector3(before.x,player.position.y,before.z)
		if controls.automatic:
			stop_stride()
	if player.position.y < -6:
		home()
		return
	var velocity := (player.position-before)/delta
	var speed_xz := Vector2(velocity.x,velocity.z).length()
	var previous_yaw := model.rotation.y
	if direction.length_squared() > 0:
		var facing := velocity if speed_xz>.45 else direction
		# Cap large reversals, finish small turns before the weight transfer.
		var error := wrapf(atan2(facing.x,facing.z)-model.rotation.y,-PI,PI)
		model.rotation.y += clampf(error*(1.-exp(-25.*delta)),-16.*delta,16.*delta)
	var floor_normal := model.global_basis.inverse()*player.get_floor_normal() if player.is_on_floor() else Vector3.UP
	model.animate(delta,velocity.length() if player.is_on_floor() else speed_xz,player.velocity.y,player.is_on_floor(),floor_normal,wrapf(model.rotation.y-previous_yaw,-PI,PI))
	var active := speed_xz > 0.2
	if active != moving:
		moving = active
		print("IslandLife moving" if moving else "IslandLife stopped")

var suspended := false
var saved_limit := 0
var saved_render := false

# GodotGLRenderView dispatches pause on the GL thread. Its next iteration
# can otherwise present into a Surface already being torn down on HOME.
# GodotRenderer dispatches resume before step(), independently of drawing.
func suspend_frames() -> void:
	if suspended:
		return
	saved_limit = Engine.max_fps
	saved_render = RenderingServer.render_loop_enabled
	suspended = true
	Engine.max_fps = 15
	RenderingServer.render_loop_enabled = false

func restore_frames() -> void:
	if suspended:
		RenderingServer.render_loop_enabled = saved_render
		Engine.max_fps = saved_limit
		suspended = false

func _exit_tree() -> void:
	restore_frames()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if OS.has_feature("android"):
			suspend_frames()
		print("IslandLife paused")
	if what == NOTIFICATION_APPLICATION_RESUMED:
		restore_frames()
		print("IslandLife resumed")
		if is_node_ready():
			ui.refresh.call_deferred()
			reset_contacts.call_deferred()

func preview_frame() -> void:
	if arm_ready:
		print("IslandLife preview interactive_ms=",Time.get_ticks_msec()," frame=",Engine.get_frames_drawn())
		RenderingServer.frame_post_draw.disconnect(preview_frame)

# Read-only CI telemetry after rendering. Input is always sent through adb.
func probe() -> void:
	if lab:
		return
	var screen := get_viewport().get_screen_transform()*controls.get_global_transform_with_canvas()
	var safe := screen*Rect2(Vector2.ZERO,controls.size)
	var hud := controls
	var status := {
		"automatic":hud.automatic,"sprint":stride.sprinting,"air_used":stride.air_used,"speed":Vector2(player.velocity.x,player.velocity.z).length(),
		"wall":player.is_on_wall(),"ms":controls.average_ms,"stats":controls.stats,"eco":controls.eco,"frame":Engine.get_frames_drawn(),"size":[get_window().size.x,get_window().size.y],
		"safe":[safe.position.x,safe.position.y,safe.size.x,safe.size.y],
		"pos":[player.position.x,player.position.y,player.position.z],
		"camera":[arm.rotation.x,arm.rotation.y,distance],"length":arm.spring_length,
		"stick":hud.stick_id,"dash":hud.dash_id,"pins":hud.fingers.size(),
		"moving":moving,"hero":model.get_instance_id(),"parts":model.meshes.size(),"world":island.get_instance_id(),
		"hair_vertices":model.meshes[1].mesh.surface_get_array_len(0),
		"bones":model.rig.get_bone_count(),"pose":model.motion.state,"near":model.close,
		"cloth_profile":model.cloth_profile.id,"panel":model.panel_status(),
		"physics_started":arm_ready,"physics_frame":Engine.get_physics_frames(),"wall_ms":Time.get_ticks_msec(),
		"action":model.motion.actions.active if model.motion.actions else "",
		"external":model.motion.actions.external_weight if model.motion.actions else 0.,
		"jaw_neutral":model.rig.find_bone("Jaw")<0 or model.rig.get_bone_pose_rotation(model.rig.find_bone("Jaw")).is_equal_approx(model.rig.get_bone_rest(model.rig.find_bone("Jaw")).basis.get_rotation_quaternion()),
		"licenses":ui.get_node("Notices").visible
	}
	if OS.has_feature("rig_preview"):
		status.merge({"revision":model.revision,"lod_crossings":model.lod_crossings,
			"blink":model.meshes[3].get_blend_shape_value(0),"jaw":model.display_jaw,
			"fps":Engine.get_frames_per_second()})
	for key in ["walk","jump","license","view","tree","plaza","meter","detail","mode","lab"]:
		var point: Vector2
		match key:
			"tree": point = hud.center()+Vector2(55,-55)
			"plaza": point = Vector2(hud.size.x-108,50)
			"lab": point = controls.LAB.get_center()
			"mode": point = hud.mode_button().get_center()
			"meter": point = hud.STATS.get_center()
			"detail": point = Vector2(hud.size.x-270,50)
			"walk": point = hud.center()+Vector2.UP*54
			"jump": point = hud.jump_center()
			"license": point = Vector2(102,50)
			"view": point = hud.size*Vector2(.66,.44)
		point = screen*point
		status[key] = [roundi(point.x),roundi(point.y)]
	print("IslandLife frame ",JSON.stringify(status))

func quality(eco: bool) -> void:
	controls.eco = eco
	controls.queue_redraw()
	get_viewport().scaling_3d_scale = .63 if eco else 1.
	var sun := island.find_children("*","DirectionalLight3D",false,false)[0] as DirectionalLight3D
	RenderingServer.directional_shadow_atlas_set_size(512 if eco else 2048,true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 16 if eco else 40
	var tree_range := 20. if eco else 36.
	island.far_mat.set_shader_parameter("far_start",tree_range)
	for node in island.generated.get_children():
		if node is MultiMeshInstance3D:
			if node.get_meta("flora_id",100)<4:
				node.visibility_range_end = tree_range
			elif node.get_meta("flora_id",100)==6:
				node.visibility_range_end = 29 if eco else 42
				var total: int = node.multimesh.instance_count
				node.multimesh.visible_instance_count = maxi(1,total/4) if eco else -1
