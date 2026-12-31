extends "res://preview/stage.gd"
## Pack reproducible local subresources for the regular game.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(1)
		return
	var bodies: Array[Node3D] = []
	for body_name: String in ["TravelFar","Traveler"]:
		var raw := Developer.read_body(args[0].path_join(body_name+".glb"))
		if raw==null:
			quit(1)
			return
		bodies.append(raw)
		var skeleton := raw.get_node("Skeleton3D")
		for part_name: String in PARTS:
			var part := skeleton.get_node(part_name) as MeshInstance3D
			part.mesh.resource_scene_unique_id = "ArrayMesh_"+part_name
			part.skin.resource_scene_unique_id = "Skin_"+part_name
			part.mesh.surface_get_material(0).resource_scene_unique_id = "Material_"+part_name
		var packed := PackedScene.new()
		packed.resource_scene_unique_id = "PackedScene_"+body_name
		var path := args[1].path_join(body_name+".scn")
		if packed.pack(raw)!=OK:
			quit(1)
			return
		# Godot 4.8 assigns fresh IDs while packing. This generated scene has
		# no ID references, so ordered IDs keep both independent bakes identical.
		var bundle: Dictionary = packed.get("_bundled")
		if not bundle.id_paths.is_empty() or bundle.conn_count!=0:
			quit(1)
			return
		var node_ids := PackedInt32Array()
		for i in bundle.node_count:
			node_ids.append(i+1)
		bundle.node_ids = node_ids
		packed.set("_bundled",bundle)
		if ResourceSaver.save(packed,path)!=OK:
			quit(1)
			return
		var restored := (ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		parity(raw,restored,body_name)
		restored.free()
	bind_continuity(bodies[0],bodies[1])
	for body in bodies:
		body.free()
	quit(int(failed))
