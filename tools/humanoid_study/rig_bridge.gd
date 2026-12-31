extends RefCounted
## Dev-only view layer. Legacy rig keeps its IDs, cloth keeps its original bind table.

const PROFILE_PATH := "res://tools/motion/profiles/traveler.json"
var legacy_to_semantic := {}
var body: Node3D
var canonical: Skeleton3D
var ids := PackedInt32Array()
var visible_meshes: Array[MeshInstance3D] = []

static func open_glb(path: String) -> Node3D:
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	if doc.append_from_buffer(FileAccess.get_file_as_bytes(path),"",state)!=OK:
		return null
	return doc.generate_scene(state,60,false,false)

func _init() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
	for semantic: String in data.bones:
		legacy_to_semantic[data.bones[semantic]] = semantic

func canonical_name(legacy: String) -> String:
	return legacy_to_semantic.get(legacy,legacy)

func bone_map(standard: bool) -> BoneMap:
	var result := BoneMap.new()
	result.profile = SkeletonProfileHumanoid.new()
	for legacy: String in legacy_to_semantic:
		var semantic := canonical_name(legacy)
		result.set_skeleton_bone_name(semantic,semantic if standard else legacy)
	if standard:
		result.set_skeleton_bone_name(&"Root",&"Root")
	return result

func install(actor: Node3D, path: String) -> bool:
	var scene := open_glb(path)
	if scene==null:
		return false
	var rig := scene.find_child("Skeleton3D",true,false) as Skeleton3D
	if rig==null or not index_bones(actor.rig,rig):
		scene.free()
		return false
	body = actor
	canonical = rig
	var ordered := canonical.get_parent()
	ordered.remove_child(canonical)
	scene.free()
	for child in canonical.get_children():
		child.free()
	body.rig.get_parent().add_child(canonical,true)
	canonical.transform = body.rig.transform
	for original: MeshInstance3D in body.meshes:
		var display := original.duplicate() as MeshInstance3D
		original.get_parent().add_child(display)
		display.skeleton = display.get_path_to(canonical)
		var original_skin := original.skin
		display.skin = original_skin.duplicate() as Skin
		for i in display.skin.get_bind_count():
			var legacy := String(original_skin.get_bind_name(i))
			if legacy.is_empty():
				legacy = body.rig.get_bone_name(original_skin.get_bind_bone(i))
			display.skin.set_bind_name(i,canonical_name(legacy))
			display.skin.set_bind_bone(i,canonical.find_bone(canonical_name(legacy)))
		original.hide()
		visible_meshes.append(display)
	sync()
	return true

func index_bones(source: Skeleton3D, destination: Skeleton3D) -> bool:
	if source.get_bone_count()!=80 or destination.get_bone_count()!=81:
		return false
	var root := destination.find_bone("Root")
	if root<0 or destination.get_bone_parent(root)>=0 or not destination.get_bone_rest(root).is_equal_approx(Transform3D.IDENTITY):
		return false
	ids.clear()
	for i in source.get_bone_count():
		var id := destination.find_bone(canonical_name(source.get_bone_name(i)))
		if id<0 or not destination.get_bone_rest(id).is_equal_approx(source.get_bone_rest(i)):
			return false
		if not destination.get_bone_global_rest(id).is_equal_approx(source.get_bone_global_rest(i)):
			return false
		ids.append(id)
	for i in ids.size():
		var p := source.get_bone_parent(i)
		if destination.get_bone_parent(ids[i])!=(ids[p] if p>=0 else root):
			return false
	return true

func sync() -> void:
	for i in ids.size():
		canonical.set_bone_pose_position(ids[i],body.rig.get_bone_pose_position(i))
		canonical.set_bone_pose_rotation(ids[i],body.rig.get_bone_pose_rotation(i))
		canonical.set_bone_pose_scale(ids[i],body.rig.get_bone_pose_scale(i))
	canonical.force_update_all_bone_transforms()
	for i in visible_meshes.size():
		var original: MeshInstance3D = body.meshes[i]
		var display := visible_meshes[i]
		if display.mesh!=original.mesh:
			display.mesh = original.mesh
		for j in original.get_blend_shape_count():
			display.set_blend_shape_value(j,original.get_blend_shape_value(j))

func max_pose_difference() -> float:
	body.rig.force_update_all_bone_transforms()
	var difference := 0.
	for i in ids.size():
		var a: Transform3D = body.rig.get_bone_global_pose(i)
		var b := canonical.get_bone_global_pose(ids[i])
		difference = maxf(difference,a.origin.distance_to(b.origin))
		for j in 3:
			difference = maxf(difference,a.basis[j].distance_to(b.basis[j]))
	return difference

func max_skin_difference() -> float:
	# Compare the actual matrix applied to each weighted joint. With identical
	# mesh, weights and morph coefficients this also bounds skin deformation.
	var error := 0.
	for i in visible_meshes.size():
		var original: MeshInstance3D = body.meshes[i]
		var display := visible_meshes[i]
		if display.mesh!=original.mesh or display.skin.get_bind_count()!=original.skin.get_bind_count():
			return INF
		for j in original.get_blend_shape_count():
			if display.get_blend_shape_value(j)!=original.get_blend_shape_value(j):
				return INF
		for j in original.skin.get_bind_count():
			var legacy := String(original.skin.get_bind_name(j))
			var source: int = body.rig.find_bone(legacy) if not legacy.is_empty() else int(original.skin.get_bind_bone(j))
			var dest := canonical.find_bone(display.skin.get_bind_name(j))
			if source<0 or dest<0:
				return INF
			var a: Transform3D = body.rig.get_bone_global_pose(source)*original.skin.get_bind_pose(j)
			var b := canonical.get_bone_global_pose(dest)*display.skin.get_bind_pose(j)
			error = maxf(error,a.origin.distance_to(b.origin))
			for axis in 3:
				error = maxf(error,a.basis[axis].distance_to(b.basis[axis]))
	return error
