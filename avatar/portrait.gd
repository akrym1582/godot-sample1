extends RefCounted
const Loft = preload("res://avatar/loft.gd")
const SKIN := Color("cb906e")
const HAIR := Color("583123")

static func face(head: int) -> ArrayMesh:
	var m := Loft.new()
	m.bind(head)
	m.loft([
		[1.532,.012,.017,.053],[1.539,.036,.041,.038],[1.558,.056,.065,.018],
		[1.583,.067,.079,.008],[1.608,.074,.086,.004],[1.625,.077,.089,.003],
		[1.645,.077,.087,.001],[1.662,.078,.091,.001],[1.698,.079,.092,-.003],
		[1.73,.069,.078,-.008],[1.752,.042,.049,-.01],[1.758,.001,.001,-.01]
	],SKIN,28)
	# Bridge and tip, lips, lower lip highlight.
	m.loft([[1.592,.004,.004,.088],[1.598,.014,.012,.094],[1.606,.012,.014,.095],
		[1.628,.008,.009,.09],[1.654,.006,.004,.086]],SKIN.lightened(.025),12)
	m.oval(Vector3(0,1.576,.087),Vector3(.022,.004,.004),Color("8b4f43"))
	m.oval(Vector3(0,1.571,.086),Vector3(.016,.0035,.003),Color("bc7160"))
	for side in [-1,1]:
		var x: float = side*.032
		var eye := Vector3(x,1.633,.081)
		m.oval(eye,Vector3(.017,.0062,.0055),Color("f9eee1"),side*.07)
		m.oval(eye+Vector3(0,0,.004),Vector3(.0059,.006,.0028),Color("184b49"))
		m.oval(eye+Vector3(-.001,.0015,.0066),Vector3.ONE*.0016,Color.WHITE,0,6)
		m.oval(eye+Vector3(0,.005,.002),Vector3(.017,.0019,.003),HAIR,side*.06)
		m.oval(eye+Vector3(0,.014,.001),Vector3(.019,.0028,.004),HAIR,-side*.1)
		m.oval(Vector3(.077*side,1.62,-.005),Vector3(.013,.026,.017),SKIN)
		m.oval(Vector3(.081*side,1.602,.007),Vector3.ONE*.005,Color("ddb56e"))
	return m.finish()

static func hair(head: int) -> ArrayMesh:
	var m := Loft.new()
	m.bind(head)
	m.loft([[1.66,.081,.092,-.006],[1.69,.089,.103,-.003],[1.726,.084,.094,-.005],[1.754,.061,.067,-.009],[1.768,.034,.039,-.012],[1.772,.001,.001,-.012]],HAIR,24)
	m.oval(Vector3(0,1.674,-.031),Vector3(.09,.094,.09),HAIR,0,16)
	m.oval(Vector3(0,1.626,-.072),Vector3(.083,.088,.052),HAIR,0,16)
	for side in [-1,1]:
		m.oval(Vector3(side*.073,1.665,.027),Vector3(.014,.056,.036),HAIR,side*.12)
		m.oval(Vector3(side*.049,1.702,.061),Vector3(.052,.029,.036),HAIR,-side*.44)
	for i in 9:
		var angle := (i-4)*.3
		m.oval(Vector3(sin(angle)*.075,1.625,-.044-cos(angle)*.059),Vector3(.017,.071,.02),HAIR.lightened(.018*(i%3)),angle*.16)
	# Side swept locks, low tie and feathered ponytail.
	for i in 5:
		m.oval(Vector3(-.055+.02*i,1.698+.004*i,.074),Vector3(.023,.058,.019),
			HAIR.lightened(i*.027),-.89,12)
	for side in [-1,1]:
		m.oval(Vector3(.073*side,1.617,.041),Vector3(.009,.061,.015),HAIR,side*.12)
	m.loft([[1.494,.004,.006,-.171],[1.532,.031,.032,-.165],[1.58,.046,.04,-.139],
		[1.61,.031,.029,-.12],[1.628,.019,.018,-.093]],HAIR,14)
	m.oval(Vector3(0,1.609,-.121),Vector3(.037,.014,.032),Color("be8948"))
	return m.finish()

static func hat(origin: Vector3) -> ArrayMesh:
	var m := Loft.new()
	m.anchor = origin
	# Woven travel circlet with a brass bezel and sea glass.
	m.loft([[1.668,.086,.105],[1.676,.092,.111],[1.687,.092,.111],[1.69,.088,.106]],Color("65412c"),28,Vector3(0,0,-.008))
	for h in [1.675,1.686]:
		m.loft([[h,.093,.112],[h+.003,.093,.112]],Color("cc9750"),28,Vector3(0,0,-.008))
	m.oval(Vector3(0,1.678,.105),Vector3(.016,.016,.006),Color("efc573"),PI/4,8)
	m.oval(Vector3(0,1.678,.11),Vector3(.01,.013,.005),Color("14817c"),0,6)
	return m.finish(false)
