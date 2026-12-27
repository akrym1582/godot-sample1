extends RefCounted
# Cutout ribbons on the near hair mesh. UV quarters address dense to wispy
# groups from the same curve bake. Only the edges use a cutout.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var uv := PackedVector2Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var indices := PackedInt32Array()
var head := 0

func ribbon(path: Array, width: float, tile: int, facing: Vector3) -> void:
	var first := vertices.size()
	for j in 15:
		var t := j/14.
		var a: Vector3 = path[0]
		var center := a.bezier_interpolate(path[1],path[2],path[3],t)
		var tangent := a.bezier_derivative(path[1],path[2],path[3],t).normalized()
		var lateral := tangent.cross(facing).normalized()
		for side in [-1.,1.]:
			vertices.append(center+lateral*side*width)
			normals.append(lateral.cross(tangent).normalized())
			uv.append(Vector2((tile+.5+.497*side)*.25,t))
			bones.append_array(PackedInt32Array([head,0,0,0]))
			weights.append_array(PackedFloat32Array([1,0,0,0]))
		if j<14:
			var i := first+2*j
			indices.append_array(PackedInt32Array([i,i+2,i+1,i+1,i+2,i+3]))

func attach(mesh: ArrayMesh, joint: int) -> void:
	head = joint
	for i in 6:
		var x := -.061+.021*i
		ribbon([Vector3(-.014,1.744,.067),Vector3(x-.019,1.71,.121),
			Vector3(x-.01,1.663,.095),Vector3(x+.022,1.649+.011*cos(i*2.2),.088)],
			.011,1+i%3,Vector3.BACK)
	for s in [-1.,1.]:
		ribbon([Vector3(.071*s,1.703,.057),Vector3(.107*s,1.62,.054),
			Vector3(.066*s,1.56,.084),Vector3(.098*s,1.44,.05)],.012,2,Vector3.BACK)
		for i in 3:
			ribbon([Vector3(.071*s,1.643+.019*i,.042),Vector3(.115*s,1.649+.042*i,-.029),
				Vector3(.102*s,1.72+.023*i,-.166),Vector3(.022*s,1.751,-.14)],
				.018, 1+i, Vector3(s,.25,0.))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material := ShaderMaterial.new()
	material.shader = preload("res://avatar/wisps.gdshader")
	material.set_shader_parameter("locks",preload("res://avatar/fringe.png"))
	mesh.surface_set_material(1,material)
