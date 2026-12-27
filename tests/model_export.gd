extends SceneTree

# Inspection copy. Shader-only effects (blink, pores and strand sheen)
# stay in the game. Bake the vertex tint in linear space for glTF.
func _initialize() -> void:
	call_deferred("review")

func review() -> void:
	var hero := preload("res://avatar/traveler.gd").new()
	hero.name = "Traveler"
	root.add_child(hero)
	hero.motion.tree.active = false
	hero.rig.reset_bone_poses()
	for instance: MeshInstance3D in hero.detailed:
		var mesh := instance.mesh
		var arrays := mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var coords: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in colors.size():
			if instance.name=="Face" and coords[i].x < -5.:
				var r := Vector2(coords[i].x+8.,coords[i].y-.027).length()
				if r<.455:
					colors[i] = Color("22171c") if r<.21 else Color("603928")
			colors[i] = colors[i].srgb_to_linear()
		arrays[Mesh.ARRAY_COLOR] = colors
		var copy := ArrayMesh.new()
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = .55 if instance.name=="Hair" else .79
		copy.surface_set_material(0,mat)
		instance.mesh = copy
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var result := doc.append_from_scene(hero,state)
	if result==OK:
		result = doc.write_to_filesystem(state,ProjectSettings.globalize_path("res://build/Traveler.glb"))
	quit(result)
