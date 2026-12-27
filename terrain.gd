extends RefCounted

const SEA := -3.6
const STEP := 2
const HALF := 88
const SIDE := HALF*2+1
var trails: Array[PackedVector2Array] = []
var heights := PackedFloat32Array()
var grain: ImageTexture

func _init(island: Node3D) -> void:
	for route in island.get_node("Trails").get_children():
		var points := PackedVector2Array([Vector2.ZERO])
		for m: Marker3D in route.get_children():
			points.append(Vector2(m.position.x,m.position.z))
		trails.append(points)
	for m: Marker3D in island.get_node("Homes").get_children():
		var x := m.position.x
		trails.append(PackedVector2Array([Vector2(x,0),Vector2(x,m.position.z)]))
	var noise := FastNoiseLite.new()
	noise.seed = 951
	noise.frequency = 0.083
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(256,256)
	image.generate_mipmaps()
	grain = ImageTexture.create_from_image(image)

func shore(p: Vector2) -> float:
	var a := atan2(p.x,p.y)
	var radius := 142.0 + 7*sin(a*3)+6*sin(a*5)+3*sin(a*11)+2*sin(a*17)
	return lerpf(radius,142.0,1.0-smoothstep(3,24,absf(p.x))) - p.length()

func road(p: Vector2) -> float:
	var d := minf(10,p.length()-5.0)
	for trail in trails:
		for i in range(1,trail.size()):
			d = minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,trail[i-1],trail[i])))
	return d

func elevation(p: Vector2, inland: float) -> float:
	var x := p.x
	var z := p.y
	var hill := 24.0*clampf((-z-26)/68.0,0,1)*(1.0-smoothstep(9,86,absf(x)))
	var hills := 1.9*sin(x*0.072)*cos(z*0.07)+0.62*sin(0.15*x+0.1*z)+0.36*cos(0.28*z-x*0.09)
	# Flatten the full lookout footprint, with a smooth falloff behind it.
	var plateau := (1-smoothstep(6,17,absf(x)))*(1-smoothstep(102,128,-z))
	var coastal := lerpf(smoothstep(14,49,inland),1.0,plateau)
	var relief := (hill+hills*smoothstep(7,35,absf(x)))*coastal*smoothstep(24,52,p.length())
	return SEA+clampf(inland*0.16,-5,-SEA)+relief

func sample(p: Vector2) -> float:
	# Same diagonal and linear interpolation as the triangle collider.
	var cell := p/STEP+Vector2.ONE*HALF
	var x := clampi(floori(cell.x),0,SIDE-2)
	var z := clampi(floori(cell.y),0,SIDE-2)
	var i := x+z*SIDE
	var f := cell-Vector2(x,z)
	var b := heights[i+1]
	var c := heights[i+SIDE]
	if f.x+f.y <= 1:
		return heights[i]*(1-f.x-f.y)+b*f.x+c*f.y
	return heights[i+SIDE+1]*(f.x+f.y-1)+b*(1-f.y)+c*(1-f.x)

func build(parent: Node3D) -> void:
	var land := SurfaceTool.new()
	var sea := SurfaceTool.new()
	land.begin(Mesh.PRIMITIVE_TRIANGLES)
	sea.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(-HALF,HALF+1):
		for x in range(-HALF,HALF+1):
			var p := Vector2(x,z)*STEP
			var inland := shore(p)
			var h := elevation(p,inland)
			heights.append(h)
			land.set_uv(Vector2(road(p),inland))
			land.add_vertex(Vector3(p.x,h,p.y))
			sea.set_uv(Vector2(0,inland))
			var scale_edge := 4.0 if abs(x)==HALF or abs(z)==HALF else 1.0
			sea.add_vertex(Vector3(p.x*scale_edge,SEA,p.y*scale_edge))
	for z in SIDE-1:
		for x in SIDE-1:
			var a := z*SIDE+x
			var water := minf(minf(heights[a],heights[a+1]),minf(heights[a+SIDE],heights[a+SIDE+1])) < SEA+0.1
			for idx in [a,a+1,a+SIDE,a+1,a+SIDE+1,a+SIDE]:
				land.add_index(idx)
				if water:
					sea.add_index(idx)
	land.generate_normals()
	var ground := surface(parent,land,preload("res://coast.gdshader"))
	ground.create_trimesh_collision()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface(parent,sea,preload("res://tide.gdshader")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func surface(parent: Node3D, st: SurfaceTool, shader: Shader) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("grain",grain)
	mesh.material_override = mat
	parent.add_child(mesh)
	return mesh
