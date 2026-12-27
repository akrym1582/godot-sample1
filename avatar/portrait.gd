extends RefCounted
const SKIN := Color("ecb79c")
const HAIR := Color("181828")

const HeadData = preload("res://avatar/head_data.gd")
const DATA: HeadData = preload("res://avatar/head.tres")

static func face(head: int) -> ArrayMesh:
	var skin := SKIN
	var iris := Color("995337")
	var m := preload("res://avatar/detail.gd").new()
	m.bind(head)
	m.vertices = DATA.points.duplicate()
	m.normals = DATA.directions.duplicate()
	m.indices = DATA.near_faces.duplicate()
	m.distant = DATA.far_faces.duplicate()
	for idx in DATA.makeup.size():
		var mask := DATA.makeup[idx]
		var v := m.vertices[idx]
		# Compress the lip opening slightly and raise the corners of the mouth.
		if v.z>.05 and v.y<1.594:
			var influence := exp(-pow((v.y-1.554)/.018,2)-pow((v.x)/.032,4))
			v.y += influence*(.005*smoothstep(.004,.025,absf(v.x))-.28*(v.y-1.554))
			m.vertices[idx] = v
		var color := skin.lerp(Color("c75853"),mask.g*.29)
		color = color.lerp(Color("773f41"),mask.b*.59)
		color = color.lerp(Color("af3844"),mask.r*.54)
		m.colors.append(color.darkened(mask.a))
		m.bones.append_array(PackedInt32Array([head,0,0,0]))
		m.weights.append_array(PackedFloat32Array([1,0,0,0]))
	for side: int in [-1,1]:
		var eye := Vector3(.0312*side,1.6249,.0639)
		var cornea := m.vertices.size()
		m.oval(eye,Vector3(.016,.015,.016),Color("efe3d7"),0,20)
		m.oval(eye+Vector3(0,0,.015),Vector3(.007,.007,.0016),iris.darkened(.47),0,16)
		m.oval(eye+Vector3(0,-.0006,.0158),Vector3(.0057,.0059,.0012),iris,0,16)
		m.oval(eye+Vector3(0,0,.0167),Vector3(.003,.003,.0007),HAIR)
		# Iris falls into the upper lid shadow, with a warm crescent below.
		for i in range(cornea,m.vertices.size()):
			var v := m.vertices[i]
			var shade := smoothstep(1.624,1.631,v.y)
			m.colors[i] = m.colors[i].lerp(Color("452d36"),.48*shade)
		m.oval(eye+Vector3(-.002,.0016,.0173),Vector3.ONE*.0011,Color.WHITE)
		m.oval(eye+Vector3(.002,-.002,.017),Vector3.ONE*.00064,Color("ffda93"))
		# Upper lid, individual outer lashes and tapered brows.
		var d := float(side)
		var lid := skin.lerp(Color("933f42"),.31)
		m.sweep([Vector3(.015*d,1.626,.079),Vector3(.022*d,1.635,.082),
			Vector3(.04*d,1.635,.079),Vector3(.05*d,1.629,.071)],.0021,.0011,lid,.12)
		m.sweep([Vector3(.018*d,1.623,.078),Vector3(.027*d,1.616,.081),
			Vector3(.04*d,1.618,.078),Vector3(.048*d,1.627,.073)],.0011,.0008,lid,.16)
		m.sweep([Vector3(.016*d,1.626,.080),Vector3(.023*d,1.632,.083),
			Vector3(.042*d,1.631,.081),Vector3(.051*d,1.629,.072)],.0011,.001,HAIR)
		m.sweep([Vector3(.015*d,1.64,.086),Vector3(.024*d,1.643,.087),
			Vector3(.038*d,1.65,.085),Vector3(.053*d,1.639,.072)],.00185,.0012,Color("41262a"))
		for i in 6:
			var base := Vector3((.036+i*.0017)*d,1.6301-.0001*i,.080-.00074*i)
			m.sweep([base,base+Vector3(.001*d,0,.001),base+Vector3(.002*d,.001,.002),
				base+Vector3(.003*d,.002,.0025)],.00046,.00042,HAIR,.04,4,Vector3.BACK,true)
		m.oval(Vector3(.085*side,1.586,-.011),Vector3(.004,.014,.005),Color("cf4334"))
	return m.finish()
