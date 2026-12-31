extends RefCounted
## Keep legacy motion math in its original bind frame on one actual Skeleton3D.
## The optional transforms are static; no second control skeleton is retained.

var skeleton: Skeleton3D
var legacy_names := PackedStringArray()
var old_rest := {}
var old_global := {}
var before := {}
var after := {}
var before_inverse := {}
var before_q := {}
var after_q := {}

func _init(target: Skeleton3D, legacy: Skeleton3D = null, aliases: Dictionary = {}) -> void:
	skeleton = target
	if not legacy:
		return
	legacy_names.resize(target.get_bone_count())
	for i in legacy.get_bone_count():
		var name := legacy.get_bone_name(i)
		var dest := target.find_bone(aliases.get(name,name))
		assert(dest>=0,"Missing legacy bone "+name)
		legacy_names[dest] = name
		var rest := legacy.get_bone_rest(i)
		var global_rest := legacy.get_bone_global_rest(i)
		old_rest[dest] = rest
		old_global[dest] = global_rest
		var correction := global_rest.affine_inverse()*target.get_bone_global_rest(dest)
		assert(correction.origin.length()<.00005,"Moved legacy joint "+name)
		correction.origin = Vector3.ZERO
		correction.basis = correction.basis.orthonormalized()
		after[dest] = correction
		var left := target.get_bone_rest(dest)*correction.affine_inverse()*rest.affine_inverse()
		before[dest] = left
		before_inverse[dest] = left.affine_inverse()
		before_q[dest] = left.basis.get_rotation_quaternion()
		after_q[dest] = correction.basis.get_rotation_quaternion()

func get_bone_name(id: int) -> String:
	if not legacy_names.is_empty() and not legacy_names[id].is_empty():
		return legacy_names[id]
	return skeleton.get_bone_name(id)

func get_bone_rest(id: int) -> Transform3D:
	return old_rest[id] if old_rest.has(id) else skeleton.get_bone_rest(id)

func get_bone_global_rest(id: int) -> Transform3D:
	return old_global[id] if old_global.has(id) else skeleton.get_bone_global_rest(id)

func get_bone_global_pose(id: int) -> Transform3D:
	var pose := skeleton.get_bone_global_pose(id)
	if after.has(id):
		pose *= (after[id] as Transform3D).affine_inverse()
	return pose

func get_bone_pose_position(id: int) -> Vector3:
	var value := skeleton.get_bone_pose_position(id)
	return (before_inverse[id] as Transform3D)*value if before_inverse.has(id) else value

func get_bone_pose_rotation(id: int) -> Quaternion:
	var value := skeleton.get_bone_pose_rotation(id)
	return (before_q[id] as Quaternion).inverse()*value*(after_q[id] as Quaternion).inverse() if before_q.has(id) else value

func set_bone_pose_position(id: int, value: Vector3) -> void:
	skeleton.set_bone_pose_position(id,(before[id] as Transform3D)*value if before.has(id) else value)

func set_bone_pose_rotation(id: int, value: Quaternion) -> void:
	skeleton.set_bone_pose_rotation(id,((before_q[id] as Quaternion)*value*(after_q[id] as Quaternion)).normalized() if before_q.has(id) else value)
