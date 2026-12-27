extends RefCounted
const Loft = preload("res://avatar/loft.gd")
const Portrait = preload("res://avatar/portrait.gd")
const INK := Color("353440")
const TRIM := Color("703a29")
const LINEN := Color("e6d8b6")
const LEATHER := Color("64422e")

static func body(rig: Skeleton3D) -> ArrayMesh:
	var m := Loft.new()
	m.bind(rig.find_bone("Spine"),rig.find_bone("Head"),1.55,.08)
	# Neck remains covered by the collar through head turns.
	m.loft([[1.39,.079,.067],[1.48,.058,.056],[1.535,.051,.052],[1.595,.054,.056]],Portrait.SKIN)
	for side in [-1,1]:
		var suffix := "L" if side>0 else "R"
		m.bind(rig.find_bone("Hand"+suffix),rig.find_bone("Elbow"+suffix),.826,.052)
		var x: float = side*.282
		m.loft([[.72,.015,.024,.046],[.754,.024,.042,.032],[.8,.027,.036,.022],
			[.838,.03,.035,.019],[.922,.043,.048,.003]],Portrait.SKIN,10,Vector3(x,0,0))
		for f in 4:
			m.oval(Vector3(x-side*.008,.702+absf(f-1.5)*.009,.014+.019*f),Vector3(.012,.044,.0098),Portrait.SKIN,side*-.17,6)
		m.oval(Vector3(x-side*.013,.751,.077),Vector3(.014,.038,.014),Portrait.SKIN,side*-.15,8)
	return m.finish()

const BRASS := Color("d0a059")
const TEAL := Color("136461")
const DARK := Color("372820")

static func tunic(rig: Skeleton3D) -> ArrayMesh:
	var m := Loft.new()
	var chest := rig.find_bone("Spine")
	var root := rig.find_bone("Pelvis")
	m.bind(root,chest,1.12,.18)
	m.loft([[.862,.207,.144],[.873,.213,.149],[.93,.211,.14],[1.03,.185,.127],
		[1.15,.164,.115],[1.3,.185,.124],[1.42,.17,.082],[1.45,.05,.054]],LINEN,22)
	m.loft([[.87,.214,.15],[.884,.214,.15]],TRIM,22)
	# Two-tone leather jerkin, tapered at the waist.
	m.loft([[.953,.208,.15],[.97,.206,.149],[1.025,.191,.133],[1.096,.174,.124],
		[1.15,.173,.12],[1.218,.175,.125],[1.295,.192,.14,.011],[1.354,.206,.131,.009],
		[1.395,.214,.118],[1.421,.201,.097],[1.457,.10,.079],[1.458,.05,.058]],LEATHER,24)
	m.loft([[1.04,.196,.139],[1.06,.194,.137],[1.102,.182,.13],[1.11,.174,.126]],DARK,24)
	m.oval(Vector3(0,1.075,.138),Vector3(.046,.037,.012),BRASS)
	m.oval(Vector3(0,1.075,.147),Vector3(.032,.024,.009),DARK)
	m.oval(Vector3(-.159,1.024,.095),Vector3(.065,.076,.044),TRIM,.15)
	m.oval(Vector3(-.156,1.047,.123),Vector3(.062,.034,.025),Color("9d6238"))
	m.oval(Vector3(-.156,1.033,.148),Vector3.ONE*.009,BRASS,0,6)
	for i in 4:
		for side in [-1,1]:
			m.oval(Vector3(0,1.146+i*.043,.126+maxi(i-1,0)*.013),Vector3(.003,.033,.003),Color("c59662"),side*.99,6)
	m.bind(chest)
	m.loft([[1.388,.211,.128],[1.412,.218,.117],[1.456,.129,.083],[1.476,.06,.068]],TRIM,24)
	m.loft([[1.423,.133,.116],[1.449,.124,.101],[1.497,.078,.076],[1.5,.064,.064]],LINEN,22)
	for side in [-1,1]:
		var suffix := "L" if side>0 else "R"
		var x: float = side
		var arm := rig.find_bone("Arm"+suffix)
		var elbow := rig.find_bone("Elbow"+suffix)
		m.bind(elbow,arm,1.107,.115)
		m.loft([[.865,.044,.048,.012,.282*x],[.98,.058,.063,.0,.28*x],
			[1.056,.068,.07,-.012,.27*x],[1.09,.076,.072,-.016,.267*x],
			[1.116,.064,.066,-.015,.264*x],[1.18,.067,.075,-.008,.257*x],
			[1.265,.08,.084,0,.247*x],[1.337,.081,.083,0,.225*x],
			[1.386,.075,.076,0,.211*x],[1.422,.056,.062,0,.194*x],
			[1.434,.008,.011,0,.19*x]],LINEN)
		# Bracers follow the forearm. Separate weighted rings close the elbow.
		m.bind(elbow)
		m.loft([[.825,.042,.044,.02,.282*x],[.86,.05,.054,.013,.282*x],
			[.997,.069,.074,-.007,.278*x],[1.036,.07,.076,-.011,.274*x]],TRIM,14)
		for h in [0.86,1.01]:
			var r := .052 if h<.9 else .073
			m.loft([[h,r,r+.005],[h+.013,r,r+.005]],BRASS,12,Vector3(.28*x,0,.013 if h<.9 else -.009))
		m.bind(arm)
		var shoulder := Vector3(.231*x,1.359,0)
		for tier in 2:
			var layer := shoulder+Vector3(.016*x,-.049,0)*tier
			m.loft([[-.027,.098,.11],[.01,.098,.115],[.067,.078,.089],[.098,.029,.042],
				[.099,.001,.001]],Color("855137") if tier==0 else LEATHER,14,layer)
			m.loft([[-.03,.099,.112],[-.019,.1,.114]],BRASS,14,layer)
		m.oval(shoulder+Vector3(0,.019,.116),Vector3.ONE*.009,BRASS,0,6)
	return m.finish()

static func mantle(rig: Skeleton3D) -> ArrayMesh:
	var m := Loft.new()
	m.bind(rig.find_bone("Spine"))
	m.loft([[1.379,.194,.156],[1.403,.241,.152],[1.452,.208,.132],[1.476,.14,.103],
		[1.48,.092,.089]],TEAL,24)
	m.loft([[1.38,.193,.16],[1.39,.212,.161]],BRASS,24)
	m.oval(Vector3(0,1.388,.158),Vector3(.042,.042,.012),BRASS)
	m.oval(Vector3(0,1.388,.166),Vector3(.027,.031,.012),Color("1e8881"))
	m.bind(rig.find_bone("Cape"),rig.find_bone("Spine"),1.402,.055)
	m.loft([[.824,.223,.019,-.232],[.87,.243,.034,-.225],[1.04,.23,.048,-.196],
		[1.25,.221,.051,-.174],[1.37,.21,.049,-.142],[1.431,.161,.052,-.106],
		[1.453,.11,.044,-.089]],TEAL,24)
	m.loft([[.836,.232,.028,-.23],[.851,.241,.034,-.228]],BRASS,24)
	# Four pointed compass rose, embroidered on the back.
	for i in 4:
		var a := i*PI/2
		var length := .128 if i%2==0 else .085
		m.loft([[0,.026,.004],[length,.001,.001]],BRASS,6,
			Vector3(0,1.12,-.249),Basis(Vector3.BACK,a))
	m.oval(Vector3(0,1.12,-.255),Vector3(.022,.022,.008),Color("99d5c2"))
	return m.finish()

static func trousers(rig: Skeleton3D) -> ArrayMesh:
	var m := Loft.new()
	m.bind(rig.find_bone("Pelvis"))
	m.loft([[.827,.102,.066],[.859,.17,.109],[.91,.193,.125],[.958,.18,.108]],INK)
	for side in [-1,1]:
		var suffix := "L" if side>0 else "R"
		m.bind(rig.find_bone("Knee"+suffix),rig.find_bone("Thigh"+suffix),.53,.13)
		var x: float = side*.1
		m.loft([[.137,.056,.064],[.189,.054,.063],[.254,.056,.065,-.008],[.338,.065,.079,-.015],
			[.407,.068,.073,-.009],[.49,.062,.071],[.53,.067,.074,.006],[.568,.068,.079,.007],
			[.665,.076,.087,.002],[.738,.087,.097],[.825,.095,.112],[.899,.098,.118],
			[.937,.084,.09],[.954,.038,.046]],INK,16,Vector3(x,0,0))

	return m.finish()

static func boots(rig: Skeleton3D) -> ArrayMesh:
	var m := Loft.new()
	for suffix in ["L","R"]:
		m.bind(rig.find_bone("Foot"+suffix))
		var p := Vector3(.1 if suffix=="L" else -.1,0,0)
		m.loft([[.002,.001,.001,.047],[.002,.063,.142,.047],[.029,.067,.148,.047],
			[.039,.065,.144,.047]],Color("382c28"),16,p)
		m.loft([[.033,.065,.143,.047],[.07,.066,.141,.047],[.088,.063,.132,.042],
			[.105,.061,.096,.018],[.145,.061,.073],[.18,.063,.073],[.181,.049,.057]],LEATHER,16,p)
		m.bind(rig.find_bone("Foot"+suffix),rig.find_bone("Knee"+suffix),.132,.064)
		m.loft([[.115,.063,.081],[.17,.066,.076],[.245,.063,.07,-.008],[.335,.076,.087,-.014],
			[.432,.081,.09,-.009],[.444,.068,.076,-.009]],LEATHER,14,p)
		m.loft([[.383,.083,.095,-.012],[.445,.084,.096,-.008]],TRIM,14,p)
		m.loft([[.427,.085,.096,-.009],[.439,.085,.097,-.008]],BRASS,14,p)
		for i in 5:
			for side in [-1,1]:
				m.oval(p+Vector3(0,.201+i*.039,.069),Vector3(.003,.031,.004),Color("bb8b5d"),side*.97,6)
	return m.finish()
