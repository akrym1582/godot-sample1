extends Node3D

const Art = preload("res://art.gd")
var player := CharacterBody3D.new()
var model := Node3D.new()
var arm := SpringArm3D.new()
var controls := preload("res://controls.gd").new()
var phase := 0.0
var distance := 5.4
var moving := false

func _ready() -> void:
	add_child(preload("res://plaza.gd").new())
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
		print("IslandLife controls ",controls.size," ",DisplayServer.window_get_size())

func home() -> void:
	controls.clear()
	player.position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	model.rotation.y = PI
	arm.rotation = Vector3(-0.25,0,0)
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
	player.move_and_slide()
	if Vector2(player.position.x,player.position.z).length() > 26:
		var edge := Vector2(player.position.x,player.position.z).limit_length(26)
		player.position = Vector3(edge.x,player.position.y,edge.y)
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
	for x in [-0.17,0.17]:
		Art.part(model,Vector3(x,0.23,0),Vector3(0.26,0.46,0.29),"30435c","disc")
		Art.part(model,Vector3(x*2,0.64,0),Vector3(0.21,0.46,0.22),"ffcb98")
	Art.part(model,Vector3(0,0.67,0),Vector3(0.69,0.8,0.59),"ff6055")
	Art.part(model,Vector3(0,1.32,0),Vector3(0.97,0.95,0.93),"ffcb98")
	Art.part(model,Vector3(0,1.61,-0.06),Vector3(1.04,0.64,1),"633942")
	for x in [-0.18,0.18]:
		Art.part(model,Vector3(x,1.34,0.43),Vector3(0.09,0.15,0.07),"382d43")
	Art.part(model,Vector3(0,1.76,0),Vector3(1.04,0.39,1),"f1a932")
	Art.part(model,Vector3(0,1.71,0.43),Vector3(1,0.1,0.73),"ffbe47")
	Art.part(model,Vector3(0,0.78,-0.31),Vector3(0.55,0.56,0.26),"276573","box")
	Art.part(model,Vector3(0,0.89,-0.46),Vector3(0.53,0.19,0.08),"49aaac","box")
	Art.part(model,Vector3(0,0.79,-0.52),Vector3(0.12,0.12,0.05),"ffdc66","box")
