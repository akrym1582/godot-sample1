extends RefCounted

static func part(parent: Node3D, p: Vector3, size: Vector3, color: String, kind: String = "ball") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	match kind:
		"box":
			m.mesh = BoxMesh.new()
		"cone", "disc":
			var c := CylinderMesh.new()
			c.radial_segments = 12
			c.rings = 1
			c.height = 1
			c.top_radius = 0 if kind == "cone" else 0.5
			m.mesh = c
		_:
			var b := SphereMesh.new()
			b.radial_segments = 12
			b.rings = 6
			m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 1
	m.material_override = mat
	m.position = p
	m.scale = size
	parent.add_child(m)
	return m

static func light(parent: Node3D,grain: Texture2D) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = preload("res://sky.gdshader")
	atmosphere.set_shader_parameter("grain",grain)
	sky.sky_material = atmosphere
	env.environment.sky = sky
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color("cedfdd")
	env.environment.fog_density = 0.0025
	env.environment.fog_sky_affect = 0.12
	env.environment.ambient_light_color = Color("c2d3e3")
	env.environment.ambient_light_energy = 0.43
	parent.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38,-40,0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 44
	sun.light_color = Color("ffe8bf")
	sun.light_energy = 0.49
	sun.shadow_blur = 2.0
	parent.add_child(sun)

static func button(parent: Control, label: String, pos: Vector2, size: Vector2, color: String = "126261") -> Button:
	var b := Button.new()
	b.text = label
	b.name = label
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size",18)
	for state: String in ["normal","pressed","hover","focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(color).lightened(0.16 if state == "pressed" else 0)
		s.set_corner_radius_all(22)
		s.set_border_width_all(2)
		s.border_color = Color("fff8da")
		b.add_theme_stylebox_override(state,s)
	parent.add_child(b)
	return b
