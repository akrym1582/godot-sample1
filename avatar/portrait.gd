extends RefCounted
const Loft = preload("res://avatar/loft.gd")
const SKIN := Color("ecb79c")
const HAIR := Color("181828")

static func face(head: int) -> ArrayMesh:
	var m := Loft.new()
	m.bind(head)
	m.loft([
		[1.532,.006,.017,.053],[1.539,.025,.041,.038],[1.558,.046,.065,.018],
		[1.583,.064,.079,.008],[1.608,.074,.086,.004],[1.625,.077,.089,.003],
		[1.645,.077,.087,.001],[1.662,.078,.091,.001],[1.698,.079,.092,-.003],
		[1.73,.069,.078,-.008],[1.752,.042,.049,-.01],[1.758,.001,.001,-.01]
	],SKIN,28)
	# Bridge and tip, lips, lower lip highlight.
	m.loft([[1.592,.004,.004,.088],[1.598,.009,.008,.09],[1.606,.008,.008,.092],
		[1.628,.008,.009,.09],[1.654,.006,.004,.086]],SKIN.lightened(.025),12)
	m.oval(Vector3(0,1.576,.087),Vector3(.017,.003,.004),Color("a63b41"))
	m.oval(Vector3(0,1.571,.086),Vector3(.013,.003,.004),Color("dc6560"))
	for side in [-1,1]:
		var x: float = side*.032
		var eye := Vector3(x,1.626,.083)
		m.oval(eye,Vector3(.022,.011,.007),Color("fff8f0"),side*.16,16)
		m.oval(eye+Vector3(0,0,.005),Vector3(.01,.011,.004),Color("342032"))
		m.oval(eye+Vector3(0,-.003,.008),Vector3(.007,.007,.002),Color("995337"))
		m.oval(eye+Vector3(0,.002,.009),Vector3(.005,.007,.002),HAIR)
		m.oval(eye+Vector3(-.004,.005,.011),Vector3.ONE*.0026,Color.WHITE,0,8)
		m.oval(eye+Vector3(side*.002,.009,.006),Vector3(.023,.003,.004),HAIR,side*.15)
		m.oval(eye+Vector3(side*.018,.008,.004),Vector3(.01,.002,.003),HAIR,side*.43)
		m.oval(eye+Vector3(0,.022,.001),Vector3(.021,.0025,.004),HAIR,side*.13)
		m.oval(Vector3(.077*side,1.62,-.005),Vector3(.013,.026,.017),SKIN)
		m.oval(Vector3(.081*side,1.592,.007),Vector3(.004,.014,.005),Color("cf4334"))
	return m.finish()

static func hair(head: int,tail: int) -> ArrayMesh:
	var m := Loft.new()
	m.bind(head)
	m.loft([[1.66,.081,.092,-.006],[1.69,.09,.104,-.003],[1.726,.084,.094,-.005],[1.754,.061,.067,-.009],[1.768,.034,.039,-.012],[1.772,.001,.001,-.012]],HAIR,24)
	m.oval(Vector3(0,1.671,-.045),Vector3(.093,.092,.089),HAIR,0,16)
	m.oval(Vector3(0,1.625,-.073),Vector3(.083,.081,.052),HAIR,0,16)
	for side: int in [-1,1]:
		for i in 3:
			var x := side*(.077+i*.007)
			m.loft([[1.463+.022*i,.001,.001,.081,x*.76],[1.518+.018*i,.009,.01,.066,x],
				[1.593,.011,.016,.056-i*.019,x],[1.66,.014,.034,.048-i*.025,x*.92],
				[1.713,.009,.023,.046-i*.014,x*.7]],HAIR.lightened(.025*i),10)
		for i in 4:
			var x := side*(.018+.016*i)
			var y := 1.646+.014*sin(i*1.4)-(.021 if side==1 and i==0 else 0.)
			m.loft([[y,.001,.001,.099,x+.012],[1.674,.015,.011,.096-i*.008,x],
				[1.708,.021,.021,.082-i*.006,x*.74],[1.748,.016,.018,.048,x*.52],
				[1.767,.004,.006,.01,x*.43]],HAIR.lightened(.022*(i%3)),10)
	# The high knot fans into tapered locks behind the shoulders.
	m.bind(tail,head,1.721,.06)
	for i in range(-2,3):
		var x := i*.021
		m.loft([[1.205+.058*abs(i),.001,.001,-.35,x*1.6-.045],
			[1.318+.044*abs(i),.017,.018,-.298,x*1.3+.018],[1.453,.023,.028,-.244,x],
			[1.575,.027,.038,-.244,x*.91],[1.716,.026,.048,-.171,x*.84],
			[1.786,.021,.034,-.12,x*.69],[1.804,.004,.012,-.093,x*.32]],HAIR.lightened(.021*(i+2)),10)
	m.oval(Vector3(0,1.747,-.101),Vector3(.046,.054,.043),Color("ac2732"))
	return m.finish()

static func hat(origin: Vector3) -> ArrayMesh:
	var m := Loft.new()
	m.anchor = origin
	# A pin with five lacquered petals at the temple.
	var center := Vector3(.076,1.695,.063)
	for i in 5:
		var a := TAU*i/5
		m.oval(center+Vector3(-sin(a),cos(a),0)*.019,Vector3(.011,.019,.009),Color("cb2c32"),a)
	m.oval(center+Vector3(0,0,.011),Vector3.ONE*.011,Color("f3bf65"))
	for side: int in [-1,1]:
		m.oval(center+Vector3(side*.01,-.047,.008),Vector3(.003,.031,.004),Color("d7a048"),side*.08)
	return m.finish(false)
