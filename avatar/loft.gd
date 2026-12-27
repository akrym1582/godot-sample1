extends RefCounted
# Closed elliptical sections. Coordinates are in metres in the skeleton's bind pose.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var distant := PackedInt32Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var fibers := PackedFloat32Array()
var anchor := Vector3.ZERO
var joint := 0
var parent_joint := -1
var pivot := 0.0
var radius := 0.1

func bind(id: int, parent_id: int = -1, height: float = 0, falloff: float = 0.1) -> void:
	joint = id
	parent_joint = parent_id
	pivot = height
	radius = falloff

# Each row is [height, half width, half depth, forward offset, lateral offset].
func loft(rows: Array, color: Color, sides: int = 16, offset: Vector3 = Vector3.ZERO, basis: Basis = Basis.IDENTITY, oval_shape: bool = false) -> void:
	var base := vertices.size()
	for row in rows:
		var center := Vector3(row[4] if row.size()>4 else 0,row[0],row[3] if row.size()>3 else 0)
		for i in sides:
			var angle := TAU*i/sides
			var p := offset+basis*(center+Vector3(row[1]*sin(angle),0,row[2]*cos(angle)))
			vertices.append(p-anchor)
			colors.append(color)
			if parent_joint>=0:
				var w := smoothstep(pivot-radius,pivot+radius,p.y)
				bones.append_array(PackedInt32Array([joint,parent_joint,0,0]))
				weights.append_array(PackedFloat32Array([1-w,w,0,0]))
			else:
				bones.append_array(PackedInt32Array([joint,0,0,0]))
				weights.append_array(PackedFloat32Array([1,0,0,0]))
	for j in rows.size():
		for i in sides:
			var a := base+j*sides+i
			var b := base+j*sides+(i+1)%sides
			var c := base+j*sides+(i+sides-1)%sides
			var lo := a-sides if j>0 else a
			var hi := a+sides if j<rows.size()-1 else a
			var n := (vertices[b]-vertices[c]).cross(vertices[hi]-vertices[lo]).normalized()
			normals.append(n)
			if j<rows.size()-1:
				indices.append_array(PackedInt32Array([a,a+sides,b,b,a+sides,b+sides]))

	# At gameplay distance retain joint rings and simplify small curved details.
	var step := 2 if sides%2==0 else 1
	var rise := 2 if oval_shape else 1
	for j in range(0,rows.size()-1,rise):
		for i in range(0,sides,step):
			var a := base+j*sides+i
			var b := base+j*sides+(i+step)%sides
			var d := sides*rise
			distant.append_array(PackedInt32Array([a,a+d,b,b,a+d,b+d]))

func oval(p: Vector3,r: Vector3,color: Color,tilt: float = 0.0,sides: int = 10) -> void:
	var rows := []
	for i in 7:
		var angle := 1.56*(i/3.0-1.0)
		rows.append([sin(angle)*r.y,cos(angle)*r.x,cos(angle)*r.z])
	loft(rows,color,sides,p,Basis(Vector3.BACK,tilt),true)

func prepare_uv(_uv: PackedVector2Array) -> void:
	pass

func finish(skinned: bool = true) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var uv := PackedVector2Array()
	for v in vertices:
		uv.append(Vector2(v.x+.27*v.z,v.y+.15*v.z)*5.0)
	prepare_uv(uv)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	if skinned:
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	if not fibers.is_empty():
		arrays[Mesh.ARRAY_TANGENT] = fibers
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	arrays[Mesh.ARRAY_TANGENT] = null
	var low := ArrayMesh.new()
	# Compatibility skinning may transform even unreferenced vertices. Pack
	# only the vertices the far indices actually use, with matching weights.
	var remap := PackedInt32Array()
	remap.resize(vertices.size())
	remap.fill(-1)
	var compact := distant.duplicate()
	var points := PackedVector3Array()
	var directions := PackedVector3Array()
	var tint := PackedColorArray()
	var coords := PackedVector2Array()
	var joints := PackedInt32Array()
	var influence := PackedFloat32Array()
	for i in distant.size():
		var old := distant[i]
		if remap[old]<0:
			remap[old] = points.size()
			points.append(vertices[old])
			directions.append(normals[old])
			tint.append(colors[old])
			coords.append(uv[old])
			if skinned:
				for j in 4:
					joints.append(bones[old*4+j])
					influence.append(weights[old*4+j])
		compact[i] = remap[old]
	arrays[Mesh.ARRAY_INDEX] = compact
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = directions
	arrays[Mesh.ARRAY_COLOR] = tint
	arrays[Mesh.ARRAY_TEX_UV] = coords
	if skinned:
		arrays[Mesh.ARRAY_BONES] = joints
		arrays[Mesh.ARRAY_WEIGHTS] = influence
	low.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.set_meta("distant",low)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.89
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,mat)
	low.surface_set_material(0,mat)
	return mesh
