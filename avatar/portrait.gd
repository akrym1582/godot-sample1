extends RefCounted
const Loft = preload("res://avatar/loft.gd")
const SKIN := Color("ecb79c")
const HAIR := Color("181828")

const HeadData = preload("res://avatar/head_data.gd")
const DATA: HeadData = preload("res://avatar/head.tres")

static func face(head: int,skin: Color,iris: Color) -> ArrayMesh:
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
		var color := skin.lerp(Color("c75853"),mask.g*.22)
		color = color.lerp(Color("773f41"),mask.b*.52)
		color = color.lerp(Color("af3844"),mask.r*.65)
		m.colors.append(color.darkened(mask.a))
		m.bones.append_array(PackedInt32Array([head,0,0,0]))
		m.weights.append_array(PackedFloat32Array([1,0,0,0]))
	for side: int in [-1,1]:
		var eye := Vector3(.0312*side,1.6249,.0639)
		m.oval(eye,Vector3(.016,.015,.016),Color("efe3d7"),0,20)
		m.oval(eye+Vector3(0,0,.015),Vector3(.007,.007,.0016),iris.darkened(.47),0,16)
		m.oval(eye+Vector3(0,-.0006,.0158),Vector3(.0057,.0059,.0012),iris,0,16)
		m.oval(eye+Vector3(0,0,.0167),Vector3(.003,.003,.0007),HAIR)
		m.oval(eye+Vector3(-.002,.0016,.0173),Vector3.ONE*.0011,Color.WHITE)
		m.oval(eye+Vector3(.002,-.002,.017),Vector3.ONE*.00064,Color("ffda93"))
		# Upper lid, individual outer lashes and tapered brows.
		var d := float(side)
		m.sweep([Vector3(.016*d,1.626,.080),Vector3(.023*d,1.633,.083),
			Vector3(.042*d,1.632,.081),Vector3(.051*d,1.629,.072)],.0011,.001,HAIR)
		m.sweep([Vector3(.015*d,1.64,.086),Vector3(.024*d,1.643,.087),
			Vector3(.038*d,1.65,.085),Vector3(.053*d,1.639,.072)],.00185,.0012,Color("41262a"))
		for i in 6:
			var base := Vector3((.036+i*.0017)*d,1.6301-.0001*i,.080-.00074*i)
			m.sweep([base,base+Vector3(.001*d,0,.001),base+Vector3(.002*d,.001,.002),
				base+Vector3(.003*d,.002,.0025)],.00046,.00042,HAIR,.04,4,Vector3.BACK,true)
		m.oval(Vector3(.085*side,1.586,-.011),Vector3(.004,.014,.005),Color("cf4334"))
	return m.finish()

static func hair(head: int,tail: int,style: String,tone: Color) -> ArrayMesh:
	var m := Loft.new()
	m.bind(head)
	m.loft([[1.66,.081,.092,-.006],[1.69,.09,.104,-.003],[1.726,.084,.094,-.005],[1.754,.061,.067,-.009],[1.768,.034,.039,-.012],[1.772,.001,.001,-.012]],tone,24)
	m.oval(Vector3(0,1.671,-.045),Vector3(.093,.092,.089),tone,0,16)
	m.oval(Vector3(0,1.625,-.073),Vector3(.083,.081,.052),tone,0,16)
	for side: int in [-1,1]:
		for i in 3:
			var x := side*(.077+i*.007)
			m.loft([[(1.546 if style=="Bob" else 1.463)+.022*i,.001,.001,.081,x*.76],[(1.557 if style=="Bob" else 1.518)+.018*i,.009,.01,.066,x],
				[1.593,.011,.016,.056-i*.019,x],[1.66,.014,.034,.048-i*.025,x*.92],
				[1.713,.009,.023,.046-i*.014,x*.7]],tone.lightened(.025*i),10)
		for i in 4:
			var x := side*(.018+.016*i)
			var y := 1.653+.012*sin(i*1.4)-(.021 if side==1 and i==0 else 0.)
			m.loft([[y,.001,.001,.099,x+.012],[1.674,.015,.011,.096-i*.008,x],
				[1.708,.021,.021,.082-i*.006,x*.74],[1.748,.016,.018,.048,x*.52],
				[1.767,.004,.006,.01,x*.43]],tone.lightened(.022*(i%3)),10)
		for i in 4:
			var angle := i*.33
			var dx := side*(.09-.008*i)
			m.loft([[1.574+.014*i,.001,.001,-.033,dx],[1.655,.008,.026,-.018,dx],
				[1.707,.009,.023,.009+i*.014,dx*.92],[1.756,.003,.007,.022,dx*.45]],tone.lightened(.024+.035*sin(angle)),8)
		if style=="Twin buns":
			var center := Vector3(.092*side,1.745,-.036)
			m.oval(center,Vector3(.062,.064,.064),tone,0,16)
			for i in 3:
				m.oval(center+Vector3(0,.018*(i-1),.007),Vector3(.065,.022,.062),tone.lightened(.028*i),.3*side,14)
			m.oval(center+Vector3(.019*side,-.049,.024),Vector3(.036,.013,.029),Color("dba451"))
			m.oval(center+Vector3(.041*side,-.106,.024),Vector3(.009,.059,.01),Color("bf3241"))
	if style=="Bob" or style=="Long":
		for i in range(-9,10):
			var angle := i*.207
			var x := .093*sin(angle)
			var z := -.102*cos(angle)
			var tip := 1.511+.008*sin(i*2.1) if style=="Bob" else 1.054+.003*i*i+.027*sin(i*2.1)
			var drop := 1.604-tip
			var back := .0 if style=="Bob" else -.24
			if style=="Long":
				m.bind(tail,head,1.494,.083)
			m.loft([[tip,.002,.002,z+back,x*1.12],[tip+.18*drop,.018,.022,z+back*.94,x*1.31],
				[tip+.54*drop,.021,.028,z+back*.79,x*1.37],[1.615,.022,.025,z,x],
				[1.683,.017,.018,z*.81,x*.82]],tone.lightened((i+9)%4*.019),8)
	if style!="Ponytail":
		return m.finish()
	# The high knot fans into tapered locks behind the shoulders.
	m.bind(tail,head,1.721,.06)
	for i in range(-2,3):
		var x := i*.021
		m.loft([[1.205+.058*abs(i),.001,.001,-.35,x*1.6-.045],
			[1.318+.044*abs(i),.017,.018,-.298,x*1.3+.018],[1.453,.023,.028,-.244,x],
			[1.575,.027,.038,-.244,x*.91],[1.716,.026,.048,-.171,x*.84],
			[1.786,.021,.034,-.12,x*.69],[1.804,.004,.012,-.093,x*.32]],tone.lightened(.021*(i+2)),10)
	m.oval(Vector3(0,1.747,-.101),Vector3(.046,.054,.043),Color("ac2732"))
	return m.finish()

static func hat(origin: Vector3,style: String) -> ArrayMesh:
	var m := Loft.new()
	m.anchor = origin
	if style=="Crescent":
		for side: int in [-1,1]:
			var base := Vector3(side*.077,1.678,.072)
			for j in 4:
				var a := -side*(.31+j*.42)
				m.loft([[0,.005,.005],[.049,.015,.006],[.101-.011*j,.001,.001]],Color("edbd68"),8,base,Basis(Vector3.BACK,a))
			m.oval(base,Vector3(.017,.021,.016),Color("31948a"))
		return m.finish(false)
	# A pin with five lacquered petals at the temple.
	var center := Vector3(.076,1.695,.063)
	for i in 5:
		var a := TAU*i/5
		m.oval(center+Vector3(-sin(a),cos(a),0)*.019,Vector3(.011,.019,.009),Color("cb2c32"),a)
	m.oval(center+Vector3(0,0,.011),Vector3.ONE*.011,Color("f3bf65"))
	for side: int in [-1,1]:
		m.oval(center+Vector3(side*.01,-.047,.008),Vector3(.003,.031,.004),Color("d7a048"),side*.08)
	return m.finish(false)
