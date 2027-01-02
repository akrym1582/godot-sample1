extends "res://tests/cloth_transfer.gd"
## Record the live garment surface and rig deltas at four replay frames.
const SAMPLE_TICKS := [14, 77, 231, 255]

func skin_garment(piece: MeshInstance3D, frames: Array) -> Array:
	var arrays := piece.mesh.surface_get_arrays(0)
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := joints.size() / source.size()
	var positions := PackedVector3Array()
	positions.resize(source.size())
	for vertex in source.size():
		for slot in range(vertex * stride, (vertex + 1) * stride):
			var weight := weights[slot]
			if weight > 0.0:
				var transform: Transform3D = frames[joints[slot]]
				positions[vertex] += (transform * source[vertex]) * weight
	return [positions, arrays[Mesh.ARRAY_INDEX]]

func dump(path: String, _data: Array) -> void:
	var suffix := path.get_extension()
	if not suffix.is_valid_int() or not SAMPLE_TICKS.has(int(suffix)):
		return
	var model = current_scene.model
	var rig: Skeleton3D = model.rig
	var names := PackedStringArray()
	var transforms := PackedVector3Array()
	for index in rig.get_bone_count():
		var delta := rig.get_bone_global_pose(index) * rig.get_bone_global_rest(index).affine_inverse()
		names.append(rig.get_bone_name(index))
		transforms.append_array(PackedVector3Array([delta.basis.x, delta.basis.y, delta.basis.z, delta.origin]))
	var coat := skin_garment(model.coat.mesh, model.coat.frames)
	var hakama := skin_garment(model.tube.mesh, model.tube.cloth_frames)
	var label := path.get_basename()
	var bones := FileAccess.open(label + ".bones", FileAccess.WRITE)
	bones.store_string(JSON.stringify(names))
	bones.close()
	super.dump(path, [transforms, coat[0], coat[1], hakama[0], hakama[1]])
