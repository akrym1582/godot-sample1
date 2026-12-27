extends Node3D

const Island = preload("res://island.gd")
const Traveler = preload("res://avatar/traveler.gd")
var island := preload("res://island.tscn").instantiate() as Island
var player := CharacterBody3D.new()
var model := Traveler.new()
var arm := SpringArm3D.new()
var controls := preload("res://controls.gd").new()
var distance := 5.4
var moving := false
var ui := preload("res://safe_frame.gd").new()
var editor := preload("res://wardrobe/editor.gd").new()

func _ready() -> void:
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
	model.featured = not (OS.has_feature("editor") and "--wardrobe-test" in OS.get_cmdline_user_args())
	player.add_child(model)
	player.add_child(arm)
	arm.position.y = 1.2
	arm.add_excluded_object(player.get_rid())
	arm.margin = 0.17
	var camera := Camera3D.new()
	camera.fov = 54
	arm.add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	ui.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	ui.add_child(editor)
	ui.reframed.connect(reset_contacts)
	get_viewport().size_changed.connect(reset_contacts)
	if OS.has_feature("editor") and "--wardrobe-test" in OS.get_cmdline_user_args():
		editor.path = "user://test-wardrobe.json"
		controls.allow_wardrobe = true
		model.wear(Traveler.catalog.restore(editor.path))
	controls.wardrobe_requested.connect(func() -> void:
		controls.clear()
		controls.hide()
		island.hide()
		model.hide()
		editor.start(model))
	editor.finished.connect(func() -> void:
		island.show()
		model.show()
		controls.show())
	if OS.has_feature("avd"):
		print("IslandLife hero ",model.look.Hair)
		RenderingServer.frame_post_draw.connect(probe)
	home()
	print("IslandLife ready")
	if OS.has_feature("avd"):
		await get_tree().create_timer(2.0).timeout
		print("IslandLife profile fps=",Engine.get_frames_per_second()," static_bytes=",OS.get_static_memory_usage()," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("IslandLife controls ",controls.size," ",DisplayServer.window_get_size())

func reset_contacts() -> void:
	controls.clear()
	editor.layout()
	update_zoom()

func home() -> void:
	controls.clear()
	player.position = island.get_node("Plaza").position
	player.velocity = Vector3.ZERO
	model.rotation.y = PI
	arm.rotation = Vector3(-0.125,0,0)
	distance = 5.4
	update_zoom()

func rotate_view(delta: Vector2) -> void:
	arm.rotation.y -= delta.x*0.006
	arm.rotation.x = clampf(arm.rotation.x-delta.y*0.005,-1.1,0.12)

func change_distance(delta: float) -> void:
	distance = clampf(distance+delta*0.016,2.7,9)
	update_zoom()

func update_zoom() -> void:
	arm.spring_length = distance*(1.2 if controls.size.y > controls.size.x else 1.0)
	model.update_detail(minf(arm.spring_length,arm.get_hit_length()))

func _process(_delta: float) -> void:
	# Use the final camera position after the physics step. A pinch or camera
	# cut can shorten the arm before the next spring collision query.
	model.update_detail(minf(arm.spring_length,arm.get_hit_length()))

func _physics_process(delta: float) -> void:
	if editor.visible:
		return
	var direction := Vector3(controls.stick.x,0,controls.stick.y).rotated(Vector3.UP,arm.rotation.y)
	var speed := 8.0 if controls.dash_id >= 0 else 4.0
	player.velocity.x = direction.x*speed
	player.velocity.z = direction.z*speed
	if controls.jump and player.is_on_floor():
		player.velocity.y = 7
		print("IslandLife jump")
	else:
		player.velocity.y -= 19*delta
	controls.jump = false
	var before := player.position
	player.move_and_slide()
	if not island.navigable(player.position):
		player.position = Vector3(before.x,player.position.y,before.z)
	if player.position.y < -6:
		home()
	var velocity := (player.position-before)/delta
	var speed_xz := Vector2(velocity.x,velocity.z).length()
	if direction.length_squared() > 0:
		model.rotation.y = lerp_angle(model.rotation.y,atan2(direction.x,direction.z),1.0-exp(-18.0*delta))
	var floor_normal := model.global_basis.inverse()*player.get_floor_normal() if player.is_on_floor() else Vector3.UP
	model.motion.update(delta,speed_xz,controls.dash_id >= 0,player.is_on_floor(),floor_normal)
	var active := speed_xz > 0.2
	if active != moving:
		moving = active
		print("IslandLife moving" if moving else "IslandLife stopped")

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		print("IslandLife paused")
	if what == NOTIFICATION_APPLICATION_RESUMED:
		print("IslandLife resumed")
		if is_node_ready():
			ui.refresh.call_deferred()
			reset_contacts.call_deferred()

# Read-only CI telemetry after rendering. Input is always sent through adb.
func probe() -> void:
	var screen := get_viewport().get_screen_transform()*controls.get_global_transform_with_canvas()
	var safe := screen*Rect2(Vector2.ZERO,controls.size)
	var hud := controls
	var status := {
		"frame":Engine.get_frames_drawn(),"size":[get_window().size.x,get_window().size.y],
		"safe":[safe.position.x,safe.position.y,safe.size.x,safe.size.y],
		"pos":[player.position.x,player.position.y,player.position.z],
		"camera":[arm.rotation.x,arm.rotation.y,distance],"length":arm.spring_length,
		"stick":hud.stick_id,"dash":hud.dash_id,"pins":hud.fingers.size(),
		"moving":moving,"look":model.look,"world":island.get_instance_id(),
		"licenses":ui.get_node("Notices").visible,"wardrobe":hud.allow_wardrobe
	}
	for key in ["walk","jump","license","view"]:
		var point: Vector2
		match key:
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
	get_viewport().scaling_3d_scale = .72 if eco else 1.
	var sun := island.find_children("*","DirectionalLight3D",false,false)[0] as DirectionalLight3D
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if eco else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 18 if eco else 44
	for node in island.generated.get_children():
		if node is MultiMeshInstance3D:
			if node.visibility_range_begin>0:
				node.visibility_range_begin = 24 if eco else 36
			elif node.get_meta("flora_id",100)<4:
				node.visibility_range_end = 24 if eco else 36
			elif node.get_meta("flora_id",100)==6:
				node.visible = not eco
