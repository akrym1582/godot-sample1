extends SubViewport

const Traveler = preload("res://avatar/traveler.gd")
var actor := Traveler.new()
var camera := Camera3D.new()
var zoom := 1.0

func _ready() -> void:
	own_world_3d = true
	transparent_bg = true
	render_target_update_mode = UPDATE_DISABLED
	add_child(actor)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(0,.91,4)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff4ec")
	env.ambient_light_energy = .65
	camera.environment = env
	for angle: Vector3 in [Vector3(-27,-34,0),Vector3(-31,144,0)]:
		var sun := DirectionalLight3D.new()
		add_child(sun)
		sun.rotation_degrees = angle
		sun.light_energy = .92 if angle.y<0 else 1.2
		sun.light_color = Color("fff5e6") if angle.y<0 else Color("ffe5c3")

func refresh() -> void:
	camera.size = 2.16/zoom
	camera.position.y = .91+(.91-.91/zoom)
	render_target_update_mode = UPDATE_ONCE
