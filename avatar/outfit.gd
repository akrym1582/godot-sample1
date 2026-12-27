extends RefCounted
const Loft = preload("res://avatar/loft.gd")
const Portrait = preload("res://avatar/portrait.gd")
const INK := Color("242541")
const TRIM := Color("af2330")
const LINEN := Color("fff4de")
const LEATHER := Color("352839")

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
static func tunic(rig: Skeleton3D) -> ArrayMesh:
	var m := Loft.new()
	var chest := rig.find_bone("Spine")
	m.bind(rig.find_bone("Pelvis"),chest,1.12,.18)
	m.loft([[.917,.197,.142],[.99,.177,.125],[1.091,.144,.107],[1.175,.14,.098],
		[1.245,.159,.116,.009],[1.312,.176,.129,.016],[1.362,.182,.116,.009],
		[1.41,.19,.095],[1.445,.119,.081],[1.463,.069,.064]],LINEN,24)
	m.loft([[.969,.19,.137],[1.025,.17,.126],[1.114,.151,.117],[1.131,.153,.113]],TRIM,24)
	m.loft([[1.027,.172,.128],[1.051,.167,.125]],INK,24)
	m.loft([[1.034,.173,.129],[1.042,.171,.128]],BRASS,24)
	m.oval(Vector3(.058,1.038,.123),Vector3(.032,.031,.011),BRASS,0,8)
	m.oval(Vector3(.058,1.038,.131),Vector3(.019,.019,.008),TRIM,0,8)
	m.bind(chest)
	m.loft([[1.404,.093,.09],[1.454,.076,.072],[1.49,.064,.062]],INK)
	m.loft([[1.479,.069,.064],[1.487,.066,.064]],BRASS)
	for side: int in [-1,1]:
		m.bind(chest)
		# Crossing lapels on the curved jacket.
		var end := 1.282 if side<0 else 1.121
		var rows := []
		for i in 12:
			var t := i/11.0
			var y := lerpf(end,1.46,t)
			var x := side*((y-1.305)*.584-.036*smoothstep(1.406,1.46,y))
			var z := .111+.038*exp(-pow((y-1.307)/.08,2))-.063*pow((y-1.305)/.18,2)
			rows.append([y,.027,.011,z+side*.002-.009*smoothstep(1.387,1.46,y),x])
		m.loft(rows,TRIM,12)
		m.loft(rows,LINEN,12,Vector3(-.019*side,0,.003))
		var suffix := "L" if side>0 else "R"
		var arm := rig.find_bone("Arm"+suffix)
		var elbow := rig.find_bone("Elbow"+suffix)
		m.bind(elbow,arm,1.107,.123)
		m.loft([[.821,.037,.043,.016,.282*side],[.91,.048,.052,.01,.28*side],
			[1.056,.064,.065,-.012,.27*side],[1.13,.054,.061,-.015,.264*side]],INK)
		m.loft([[.942,.084,.112,-.028,.289*side],[.985,.083,.104,-.021,.281*side],
			[1.085,.073,.092,-.022,.271*side],[1.134,.069,.079,-.015,.26*side],
			[1.236,.073,.082,0,.235*side],[1.343,.079,.084,0,.215*side],
			[1.392,.065,.076,0,.197*side],[1.423,.041,.048,0,.17*side],
			[1.436,.003,.006,0,.141*side]],LINEN)
		for h in [.943,.989]:
			m.loft([[h,.086,.115,-.027,.287*side],[h+.022,.085,.113,-.026,.285*side]],TRIM,16)
		m.loft([[.828,.041,.048],[.847,.042,.049]],BRASS,14,Vector3(.282*side,0,.016))
	return m.finish()

static func mantle(rig: Skeleton3D) -> ArrayMesh:
	var m := Loft.new()
	m.bind(rig.find_bone("Cape"),rig.find_bone("Spine"),1.402,.055)
	for side: int in [-1,1]:
		var h := .63 if side==1 else .765
		m.loft([[h,.107,.012,-.243,side*.156],[h+.06,.115,.021,-.235,side*.144],
			[.965,.106,.041,-.179,side*.093],[1.103,.087,.029,-.133,side*.073],
			[1.37,.097,.041,-.102,side*.084],[1.421,.078,.025,-.081,side*.069]],LINEN)
		m.loft([[h,.109,.016,-.244,side*.156],[h+.035,.115,.024,-.241,side*.15]],TRIM)
		m.loft([[h+.054,.117,.024,-.239,side*.144],[h+.063,.117,.024,-.237,side*.143]],BRASS)
		# A fan of five golden reeds above each hem.
		for i in range(-2,3):
			var pos := Vector3(.137*side,h+.086,-.263)
			m.oval(pos+Vector3(-sin(i*.39),cos(i*.39),0)*.04,Vector3(.008,.036,.004),BRASS,i*.39,6)
	m.oval(Vector3(0,1.047,-.18),Vector3(.119,.061,.044),TRIM)
	# Lacquered scabbard and wrapped grip on a diagonal back sling.
	m.bind(rig.find_bone("Cape"))
	var base := Vector3(.162,1.339,-.173)
	var axis := Basis(Vector3.RIGHT,.233)*Basis(Vector3.BACK,-.58)
	m.loft([[-.864,.004,.006],[-.84,.021,.019],[-.012,.028,.021],[0,.003,.003]],INK,12,base,axis)
	m.loft([[0,.021,.018],[.229,.018,.016],[.23,.001,.001]],TRIM,10,base,axis)
	for y in [-.839,-.105,-.04,.055,.108,.161,.218]:
		var r := .029 if y<0 else .022
		m.loft([[y,r,r],[y+.014,r,r]],BRASS,10,base,axis)
	m.loft([[-.011,.063,.043],[.009,.064,.043],[.012,.017,.017]],BRASS,12,base,axis)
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

		m.bind(rig.find_bone("Thigh"+suffix),rig.find_bone("Pelvis"),.94,.08)
		for i in 8:
			var a := TAU*i/8
			m.oval(Vector3(x+.091*sin(a),.774,.111*cos(a)),Vector3(.037,.203,.047),Color("313253"),0,8)
		m.loft([[.565,.136,.17],[.649,.13,.153],[.805,.113,.131],[.948,.104,.126],[.99,.076,.081]],Color("303151"),20,Vector3(x,0,0))
		m.loft([[.57,.137,.171],[.581,.137,.17]],BRASS,20,Vector3(x,0,0))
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
