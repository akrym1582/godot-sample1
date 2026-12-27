extends Node3D

const Island = preload("res://island.gd")
const Art = preload("res://art.gd")
var island := preload("res://island.tscn").instantiate() as Island
var player := CharacterBody3D.new()
var model := Node3D.new()
var arm := SpringArm3D.new()
var controls := preload("res://controls.gd").new()
var phase := 0.0
var distance := 5.4
var moving := false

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
	player.add_child(model)
	build_avatar()
	player.add_child(arm)
	arm.position.y = 1.2
	arm.add_excluded_object(player.get_rid())
	arm.margin = 0.17
	var camera := Camera3D.new()
	camera.fov = 54
	arm.add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui := Control.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.orbit.connect(rotate_view)
	controls.zoom.connect(change_distance)
	controls.reset_requested.connect(home)
	controls.resized.connect(update_zoom)
	preload("res://notices.gd").install(ui)
	var panel := ui.get_node("Notices") as Control
	panel.visibility_changed.connect(func() -> void:
		controls.clear()
		controls.visible = not panel.visible)
	home()
	print("IslandLife ready")
	if OS.has_feature("avd"):
		await get_tree().create_timer(2.0).timeout
		print("IslandLife profile fps=",Engine.get_frames_per_second()," static_bytes=",OS.get_static_memory_usage()," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("IslandLife controls ",controls.size," ",DisplayServer.window_get_size())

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

func _physics_process(delta: float) -> void:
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
	if direction.length_squared() > 0:
		model.rotation.y = lerp_angle(model.rotation.y,atan2(direction.x,direction.z),minf(delta*16,1))
		phase += delta*speed*2.5
	model.position.y = absf(sin(phase))*0.065 if not direction.is_zero_approx() and player.is_on_floor() else 0.0
	var active := Vector2(player.get_real_velocity().x,player.get_real_velocity().z).length() > 0.2
	if active != moving:
		moving = active
		print("IslandLife moving" if moving else "IslandLife stopped")

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		print("IslandLife paused")
	if what == NOTIFICATION_APPLICATION_RESUMED:
		print("IslandLife resumed")

func build_avatar() -> void:
	for side in [-1,1]:
		var x: float = side*0.117
		Art.part(model,Vector3(x,0.44,0),Vector3(0.205,0.77,0.23),"384550","disc")
		Art.part(model,Vector3(x,0.11,0.045),Vector3(0.21,0.21,0.34),"664935")
		Art.part(model,Vector3(side*0.275,1.03,0),Vector3(0.155,0.58,0.19),"b46141")
		Art.part(model,Vector3(side*0.277,0.78,0),Vector3(0.136,0.19,0.14),"cf946f")
	Art.part(model,Vector3(0,1.065,0),Vector3(0.5,0.665,0.38),"af5336","disc")
	Art.part(model,Vector3(0,1.31,0),Vector3(0.61,0.26,0.43),"b86243")
	Art.part(model,Vector3(0,1.6,0),Vector3(0.47,0.51,0.46),"e4ac84")
	Art.part(model,Vector3(0,1.68,-0.06),Vector3(0.53,0.49,0.53),"583c2e")
	for x in [-0.093,0.093]:
		Art.part(model,Vector3(x,1.59,0.21),Vector3(0.037,0.059,0.028),"382d43")
	Art.part(model,Vector3(0,1.81,0),Vector3(0.57,0.32,0.56),"c39550")
	Art.part(model,Vector3(0,1.76,0.035),Vector3(0.81,0.055,0.85),"dfbb76")
	Art.part(model,Vector3(0,1.805,0),Vector3(0.585,0.06,0.57),"694133","disc")
	Art.part(model,Vector3(0,1.13,-0.204),Vector3(0.465,0.55,0.275),"345752")
	Art.part(model,Vector3(0,1.235,-0.28),Vector3(0.435,0.23,0.16),"53736a")
	Art.part(model,Vector3(0,1.135,-0.36),Vector3(0.075,0.125,0.03),"b68e54","box")
