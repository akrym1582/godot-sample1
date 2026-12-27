extends RefCounted
const SKIN := Color("ecb79c")
const HAIR := Color("181828")

const HeadData = preload("res://avatar/head_data.gd")
const DATA: HeadData = preload("res://avatar/head.tres")

static func face(head: int) -> ArrayMesh:
	var skin := SKIN
	var iris := Color("70412e")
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
		var lip := exp(-pow((v.y-1.551)/.014,2)-pow(v.x/.028,4))*smoothstep(.053,.078,v.z)
		var cheek := exp(-pow((v.y-1.59)/.036,2)-pow((absf(v.x)-.046)/.022,2))
		v.y -= lip*(.0038*smoothstep(.003,.023,absf(v.x))+.33*(v.y-1.551))
		v.z += .0018*cheek*smoothstep(.01,.046,v.z)
		m.vertices[idx] = v
		var soften := smoothstep(.046,.075,v.z)*(.22+.32*lip)
		var forward := Vector3(6.*v.x,2.*(v.y-1.611),1.).normalized()
		m.normals[idx] = m.normals[idx].lerp(forward,soften).normalized()
		var color := skin.lerp(Color("c76159"),mask.g*.28)
		color = color.lerp(Color("773f41"),mask.b*.42)
		color = color.lerp(Color("a44750"),mask.r*.59)
		m.colors.append(color.darkened(mask.a*.76))
		m.bones.append_array(PackedInt32Array([head,0,0,0]))
		m.weights.append_array(PackedFloat32Array([1,0,0,0]))
	for side: int in [-1,1]:
		var eye := Vector3(.0312*side,1.6249,.0639)
		var cornea := m.vertices.size()
		m.oval(eye,Vector3(.016,.015,.016),Color("dfd5ca"),0,20)
		m.oval(eye+Vector3(0,0,.015),Vector3(.0066,.0066,.0016),iris.darkened(.47),0,16)
		m.oval(eye+Vector3(0,-.0001,.0158),Vector3(.0057,.0059,.0012),iris,0,16)
		m.oval(eye+Vector3(0,0,.0167),Vector3(.003,.003,.0007),HAIR)
		# Iris falls into the upper lid shadow, with a warm crescent below.
		for i in range(cornea,m.vertices.size()):
			var v := m.vertices[i]
			var shade := smoothstep(1.624,1.631,v.y)
			m.colors[i] = m.colors[i].lerp(Color("452d36"),.48*shade)
		m.oval(eye+Vector3(-.0019,.0011,.0173),Vector3.ONE*.0011,Color.WHITE)
		m.oval(eye+Vector3(.002,-.002,.017),Vector3.ONE*.00064,Color("ffda93"))
		# Eye-space UVs stay attached to the curved cornea through head
		# turns. The shader sweeps the lash line over all iris layers.
		var d := float(side)
		for i in range(cornea,m.vertices.size()):
			var offset := m.vertices[i]-eye
			m.strands[i] = Vector2(-8.+d*offset.x/.015,offset.y/.015)
		m.sweep([Vector3(.015*d,1.641,.085),Vector3(.025*d,1.645,.087),
			Vector3(.038*d,1.647,.085),Vector3(.052*d,1.639,.072)],.00175,.0012,Color("432a29"))
		m.sweep([Vector3(.018*d,1.628,.079),Vector3(.025*d,1.634,.081),
			Vector3(.038*d,1.634,.079),Vector3(.048*d,1.63,.072)],.00065,.00056,Color("b17762"),.1)
		m.oval(Vector3(.085*side,1.586,-.011),Vector3(.004,.014,.005),Color("cf4334"))
	return m.finish()
