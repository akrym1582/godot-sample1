extends RefCounted

const SEA := -3.6
const STEP := 2
const HALF := 88
const SIDE := HALF*2+1
var trails: Array[PackedVector2Array] = []
# A trail can only affect road() within its 10 m distance cap.
const BIN := 16.
var segments: Dictionary[Vector2i,PackedVector2Array] = {}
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
	for trail in trails:
		for i in range(1,trail.size()):
			var a := trail[i-1]
			var b := trail[i]
			var lo := ((a.min(b)-Vector2.ONE*10.)/BIN).floor()
			var hi := ((a.max(b)+Vector2.ONE*10.)/BIN).floor()
			for z in range(int(lo.y),int(hi.y)+1):
				for x in range(int(lo.x),int(hi.x)+1):
					var cell := Vector2i(x,z)
					if not segments.has(cell):
						segments[cell] = PackedVector2Array()
					segments[cell].append(a)
					segments[cell].append(b)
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
	var cell := Vector2i((p/BIN).floor())
	if segments.has(cell):
		var pairs := segments[cell]
		for i in range(0,pairs.size(),2):
			d = minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,pairs[i],pairs[i+1])))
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
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var coords := PackedVector2Array()
	var collision_faces := PackedVector3Array()
	var sea := SurfaceTool.new()
	sea.begin(Mesh.PRIMITIVE_TRIANGLES)
	var homes: Array[Vector2] = []
	for cottage: Marker3D in parent.get_node("Homes").get_children():
		homes.append(Vector2(cottage.position.x,cottage.position.z))
	for z in range(-HALF,HALF+1):
		for x in range(-HALF,HALF+1):
			var p := Vector2(x,z)*STEP
			var inland := shore(p)
			var h := elevation(p,inland)
			heights.append(h)
			var shade := 1.
			if absf(p.x)<28 and absf(p.y)<19:
				for home in homes:
					var d := ((p-home).abs()-Vector2(3.5,2.7)).max(Vector2.ZERO).length()
					shade = minf(shade,.64+.36*smoothstep(0,2.9,d))
				var grove := Vector2(absf(p.x)-4.,p.y+4.).length()
				shade *= .67+.33*smoothstep(.3,3.2,grove)
			colors.append(Color(shade,shade,shade))
			coords.append(Vector2(road(p),inland))
			points.append(Vector3(p.x,h,p.y))
			if x%2!=0 or z%2!=0:
				continue
			sea.set_uv(Vector2(0,inland))
			var scale_edge := 10.0 if abs(x)==HALF or abs(z)==HALF else 1.0
			sea.add_vertex(Vector3(p.x*scale_edge,SEA,p.y*scale_edge))
	for z in SIDE-1:
		for x in SIDE-1:
			var a := z*SIDE+x
			for idx in [a,a+1,a+SIDE,a+1,a+SIDE+1,a+SIDE]:
				collision_faces.append(points[idx])
			# Water is unlit and low amplitude. Keep a 4 m grid with a
			# conservative shore overlap, independent of the collision grid.
			if x%2==0 and z%2==0 and heights[a+SIDE+1]<SEA+1.0:
				var b := (z>>1)*(HALF+1)+(x>>1)
				for idx in [b,b+1,b+HALF+1,b+1,b+HALF+2,b+HALF+1]:
					sea.add_index(idx)
	# Central differences sample the same height grid across patch seams.
	for i in heights.size():
		var left := i-1 if i%SIDE>0 else i
		var right := i+1 if i%SIDE<SIDE-1 else i
		var up := i-SIDE if i>=SIDE else i
		var down := i+SIDE if i+SIDE<heights.size() else i
		var dx := (heights[left]-heights[right])/((right-left)*STEP)
		var dz := (heights[up]-heights[down])*SIDE/((down-up)*STEP)
		normals.append(Vector3(dx,1,dz).normalized())
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var surface_shape := ConcavePolygonShape3D.new()
	surface_shape.set_faces(collision_faces)
	collision.shape = surface_shape
	floor_body.add_child(collision)
	parent.add_child(floor_body)
	# Split only visual geometry. Shared borders take normals from the
	# complete grid, including the one-cell overlap at patch boundaries.
	var material := ShaderMaterial.new()
	material.shader = preload("res://coast.gdshader")
	material.set_shader_parameter("grain",grain)
	const PATCH := 44
	for row in range(0,SIDE-1,PATCH):
		for col in range(0,SIDE-1,PATCH):
			var pos := PackedVector3Array()
			var norm := PackedVector3Array()
			var shades := PackedColorArray()
			var tex := PackedVector2Array()
			for z in range(row,row+PATCH+1):
				var start := z*SIDE+col
				var end := start+PATCH+1
				pos.append_array(points.slice(start,end))
				norm.append_array(normals.slice(start,end))
				shades.append_array(colors.slice(start,end))
				tex.append_array(coords.slice(start,end))
			# Keep collision intact under the sea. Only omit fully submerged
			# visuals well below the lowest animated water level.
			var indices := PackedInt32Array()
			for z in PATCH:
				for x in PATCH:
					var a := z*(PATCH+1)+x
					var b := a+PATCH+1
					if maxf(maxf(pos[a].y,pos[a+1].y),maxf(pos[b].y,pos[b+1].y))<SEA-.5:
						continue
					for idx in [a,a+1,b,a+1,b+1,b]:
						indices.append(idx)
			if indices.is_empty():
				continue
			var part := []
			part.resize(Mesh.ARRAY_MAX)
			part[Mesh.ARRAY_COLOR] = shades
			part[Mesh.ARRAY_VERTEX] = pos
			part[Mesh.ARRAY_NORMAL] = norm
			part[Mesh.ARRAY_TEX_UV] = tex
			part[Mesh.ARRAY_INDEX] = indices
			var tile := MeshInstance3D.new()
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part)
			tile.mesh = mesh
			tile.material_override = material
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(tile)
	headlands(parent)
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

# Two broken ridgelines beyond the playable shore. The lower edge is
# submerged so even from the lookout their bases meet the water plane.
func headlands(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = 774
	noise.frequency = .014
	noise.fractal_octaves = 4
	const SAMPLES := 768
	for layer in 2:
		var radius := 960.-layer*285.
		var contour := PackedVector3Array()
		for i in SAMPLES:
			var theta := TAU*i/SAMPLES
			var dir := Vector2(sin(theta),cos(theta))
			var group := sin(4.*theta+1.35)+.68*cos(theta*9.+.36)+.4*sin(theta*15.)
			var height := (group-.06-layer*.46)*.028+noise.get_noise_2dv(dir*radius)*.028
			contour.append(Vector3(dir.x*radius,SEA+maxf(-3.,height*radius),dir.y*radius))
		# Keep silhouette samples and crossing triangles. Discard only spans
		# that are completely below the wave trough, including at the seam.
		for i in SAMPLES:
			var peak := contour[i]
			var next := (i+1)%SAMPLES
			st.set_color(Color("afcbd6"))
			st.add_vertex(Vector3(peak.x,SEA-4.,peak.z))
			st.set_color(Color("a3bfce") if layer==0 else Color("89adbc"))
			st.add_vertex(peak)
			if maxf(peak.y,contour[next].y)<SEA-.1:
				continue
			var a := (layer*SAMPLES+i)*2
			var b := (layer*SAMPLES+next)*2
			for k in [a,a+1,b,b,a+1,b+1]:
				st.add_index(k)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ridges := MeshInstance3D.new()
	ridges.name = "Headlands"
	ridges.mesh = st.commit()
	ridges.material_override = mat
	ridges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ridges)
