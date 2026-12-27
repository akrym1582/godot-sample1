extends RefCounted
const SKIN := Color("ecb79c")
const Detail = preload("res://avatar/detail.gd")

const HeadData = preload("res://avatar/head_data.gd")
const DATA: HeadData = preload("res://avatar/head.tres")

static func face(head: int) -> ArrayMesh:
	var skin := SKIN
	var m := preload("res://avatar/detail.gd").new()
	m.bind(head)
	m.vertices = DATA.points.duplicate()
	m.normals = DATA.directions.duplicate()
	m.indices = DATA.near_faces.duplicate()
	m.distant = DATA.far_faces.duplicate()
	for idx in DATA.makeup.size():
		var mask := DATA.makeup[idx]
		var v := m.vertices[idx]
		# Ease the mouth corners and close the visible seam. Keep the
		# philtrum and chin out of the deformation.
		var lip := exp(-pow((v.y-1.561)/.014,2)-pow(v.x/.028,4))*smoothstep(.053,.078,v.z)
		var cheek := exp(-pow((v.y-1.59)/.036,2)-pow((absf(v.x)-.046)/.022,2))
		v.y -= lip*(.0018*smoothstep(.003,.023,absf(v.x))+.46*(v.y-1.561))
		v.z += .0018*cheek*smoothstep(.01,.046,v.z)
		v.y += lip*(.00007+.00055*signf(v.x))*smoothstep(.008,.022,absf(v.x))
		v.x *= 1.-.048*exp(-pow((v.y-1.584)/.009,2)-pow(v.x/.018,4))*smoothstep(.06,.08,v.z)
		v.z -= .0012*exp(-pow(v.x/.012,2)-pow((v.y-1.59)/.009,2))
		m.vertices[idx] = v
		m.strands[idx] = Vector2(.5+v.x*5.,(1.75-v.y)/.27) if v.z>.026 else Vector2(4.,0.)
		var soften := smoothstep(.046,.075,v.z)*(.22+.32*lip)
		var forward := Vector3(6.*v.x,2.*(v.y-1.611),1.).normalized()
		m.normals[idx] = m.normals[idx].lerp(forward,soften).normalized()
		var color := skin.lerp(Color("c76159"),mask.g*.28)
		color = color.lerp(Color("773f41"),mask.b*.42)
		color = color.lerp(Color("aa4653"),mask.r*.68)
		m.colors.append(color.darkened(mask.a*.76))
		m.bones.append_array(PackedInt32Array([head,0,0,0]))
		m.weights.append_array(PackedFloat32Array([1,0,0,0]))
	# Occlude the open boundary behind the lip loops from oblique views.
	var seam := m.vertices.size()
	m.oval(Vector3(0,1.561,.077),Vector3(.023,.005,.003),Color("682c38"),0,16)
	for k in range(seam,m.vertices.size()):
		m.strands[k] = Vector2(4.,0.)
	for side: int in [-1,1]:
		var d := float(side)
		eye_surface(m,d,head)
		# Soft tapered brow and broken inner edge.
		for i in 7:
			var f := i/6.
			var rise := .0012*d+.0037*f+.00043*cos(i*3.7)
			var start := m.vertices.size()
			m.sweep([Vector3((.012+.008*f)*d,1.642+rise,.087+.001*f),
				Vector3(.028*d,1.643+rise,.088),
				Vector3(.042*d,1.649+rise*.43,.087),
				Vector3((.053+.003*f)*d,1.64+.002*f,.072)],.00051,.00045,Color("604036").darkened(.043*i),.12,10,Vector3.BACK,i%3!=0)
			for k in range(start,m.vertices.size()):
				m.strands[k] = Vector2(2.+d*.2,(m.vertices[k].y-1.6)*10.)
		var earring := m.vertices.size()
		m.oval(Vector3(.085*side,1.586,-.011),Vector3(.004,.014,.005),Color("cf4334"))
		for k in range(earring,m.vertices.size()):
			m.strands[k] = Vector2(4.,0.)
	# Preserve the compact gameplay LOD before applying the near sculpt.
	var mesh := m.finish()
	var close := PackedVector3Array()
	var smile := PackedVector3Array()
	close.resize(m.vertices.size())
	smile.resize(m.vertices.size())
	const SCULPT = preload("res://avatar/sculpt.tres")
	for i in SCULPT.ids.size():
		var k: int = SCULPT.ids[i]
		var p: Vector3 = SCULPT.position[i]
		var falloff := smoothstep(1.602,1.616,p.y)*(1.-smoothstep(1.636,1.648,p.y))*smoothstep(.055,.067,p.z)
		if falloff>0.:
			m.vertices[k] = m.vertices[k].lerp(p,falloff)
			m.strands[k] = Vector2(.5+p.x*5.,(1.75-p.y)/.27)
			m.normals[k] = m.normals[k].lerp(SCULPT.normal[i].lerp(Vector3(p.x*5.,0,1.),.62),falloff).normalized()
			var tone := skin.lerp(Color("b57568"),DATA.makeup[k].b*.52)
			m.colors[k] = m.colors[k].lerp(tone.lerp(Color("45222a"),SCULPT.edge[i]),falloff)
		close[k] = SCULPT.blink[i]
		smile[k] = SCULPT.warmth[i]
	# A tapered upper lash line follows the original rim through both
	# shape keys, including the inner corner. No floating strips on blink.
	for rim in [[66,63,102,60,57,54,1,0,6,9,12,15,18,21,24],
			[2306,2303,2342,2300,2297,2294,2241,2240,2246,2249,2252,2255,2258,2261,2264]]:
		var first := m.vertices.size()
		for j: int in rim.size():
			var k: int = rim[j]
			var t := j/14.
			var width := sin(t*PI)*(.00112+.00163*t)
			for h in [0.,1.]:
				m.vertices.append(m.vertices[k]+Vector3(0.,width*h-.00026,.00086))
				m.normals.append(m.normals[k])
				m.strands[m.colors.size()] = Vector2(4.,0.)
				m.colors.append(Color("372427") if h==0. else Color("603534"))
				m.bones.append_array(PackedInt32Array([head,0,0,0]))
				m.weights.append_array(PackedFloat32Array([1,0,0,0]))
				close.append(close[k])
				smile.append(smile[k])
			if j>0:
				var index := first+2*j
				m.indices.append_array(PackedInt32Array([index-2,index-1,index,index,index-1,index+1]))
	var data := mesh.surface_get_arrays(0)
	data[Mesh.ARRAY_TANGENT] = null
	data[Mesh.ARRAY_BONES] = m.bones
	data[Mesh.ARRAY_WEIGHTS] = m.weights
	data[Mesh.ARRAY_INDEX] = m.indices
	data[Mesh.ARRAY_VERTEX] = m.vertices
	data[Mesh.ARRAY_NORMAL] = m.normals
	data[Mesh.ARRAY_COLOR] = m.colors
	var coords := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	coords.resize(m.vertices.size())
	m.prepare_uv(coords)
	data[Mesh.ARRAY_TEX_UV] = coords
	mesh.clear_surfaces()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var shapes: Array[Array] = []
	for delta: PackedVector3Array in [close,smile]:
		mesh.add_blend_shape("Close" if shapes.is_empty() else "Warmth")
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		var positions := m.vertices.duplicate()
		for i in delta.size():
			positions[i] += delta[i]
		shape[Mesh.ARRAY_VERTEX] = positions
		var normals := m.normals.duplicate()
		shape[Mesh.ARRAY_NORMAL] = normals
		shapes.append(shape)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,shapes)
	return mesh

# Corneal patch, upper lid with lashes, lower lid with tear margin.
# Local x runs from the tear duct to the outer canthus on both sides.
static func eye_surface(m: Detail,d: float,head: int) -> void:
	for patch in 3:
		var base := m.vertices.size()
		for j in 7:
			var t := j/6.
			for i in 25:
				var x := i/12.-1.
				var arch := 1.-x*x
				var rim := .00144*x-.00025
				var top := rim+(.00436+.00024*d-.00077*x)*arch
				var bottom := rim-.00364*arch
				var y := lerpf(bottom-.00052,top+.00037,t)
				var z := .0801-.00445*x*x-.0022*x-.0028*pow(x,6)
				var uv := Vector2(-8.+x*d,y/.015)
				var tone := Color("c8bcb5").darkened(.26*pow(x,4))
				# Only the distant mesh and glTF use this baked iris.
				# The close-up shader replaces it with the moving pupil.
				var r := Vector2(x,y/.015-.027).length()
				if patch==0 and r<.455:
					tone = Color("22171c") if r<.21 else Color("603928")
				if patch>0:
					var upper := patch==1
					var edge := top if upper else bottom
					y = edge+(.0085 if upper else -.007)*t
					z += .0011+.00044*sin(t*PI)-.0054*t*t
					var travel := (bottom-top)*(.83 if upper else -.21)
					uv = Vector2(-3.+travel*70.*(1.-t),t)
					tone = SKIN.lerp(Color("91544d"),(.47 if upper else .46)*(1.-t))
					if j==0:
						tone = Color("41212a") if upper else Color("b7776c")
					elif j==1 and upper:
						tone = Color("643539")
					elif j==3 and upper:
						tone = Color("bc7966")
				z -= 25.*y*y
				m.vertices.append(Vector3(d*(.0312+.015*x),1.6249+y,z))
				m.normals.append(Vector3(d*(.52*x+.11),36.*y,1.).normalized())
				m.strands[m.colors.size()] = uv
				m.colors.append(tone)
				m.bones.append_array(PackedInt32Array([head,0,0,0]))
				m.weights.append_array(PackedFloat32Array([1,0,0,0]))
				if i<24 and j<6:
					var a := base+j*25+i
					var reverse := (d<0.) != (patch==2)
					if patch==0:
						quad(m.indices,a,1,reverse)
					if i%2==0 and j%2==0:
						quad(m.distant,a,2,reverse)

static func quad(dst: PackedInt32Array,a: int,step: int,reverse: bool) -> void:
	var b := a+step
	var c := a+25*step
	var e := c+step
	if reverse:
		dst.append_array(PackedInt32Array([a,b,c,b,e,c]))
	else:
		dst.append_array(PackedInt32Array([a,c,b,b,c,e]))
