extends RefCounted
const Loft = preload("res://avatar/loft.gd")
const Portrait = preload("res://avatar/portrait.gd")
const INK := Color("242541")
const TRIM := Color("af2330")
const LINEN := Color("fff4de")
const LEATHER := Color("352839")

static func body(rig: Skeleton3D,skin: Color) -> ArrayMesh:
	var m := Loft.new()
	for side in [-1,1]:
		var suffix := "L" if side>0 else "R"
		m.bind(rig.find_bone("Hand"+suffix),rig.find_bone("Elbow"+suffix),.826,.052)
		var x: float = side*.282
		m.loft([[.72,.015,.024,.046],[.754,.024,.042,.032],[.8,.027,.036,.022],
			[.838,.03,.035,.019],[.922,.043,.048,.003]],skin,10,Vector3(x,0,0))
		for f in 4:
			m.oval(Vector3(x-side*.008,.702+absf(f-1.5)*.009,.014+.019*f),Vector3(.012,.044,.0098),skin,side*-.17,6)
		m.oval(Vector3(x-side*.013,.751,.077),Vector3(.014,.038,.014),skin,side*-.15,8)
	return m.finish()

const BRASS := Color("d0a059")
static func tunic(rig: Skeleton3D,style: String,fabric: Color) -> ArrayMesh:
	var m := Loft.new()
	var chest := rig.find_bone("Spine")
	m.bind(rig.find_bone("Pelvis"),chest,1.12,.18)
	m.loft([[.953,.191,.132],[.99,.177,.125],[1.091,.144,.107],[1.175,.14,.098],
		[1.245,.159,.116,.009],[1.312,.176,.129,.016],[1.362,.182,.116,.009],
		[1.41,.19,.095],[1.445,.119,.081],[1.463,.069,.064]],fabric,24)
	m.loft([[.939,.203,.149],[.969,.196,.142],[1.025,.17,.126],[1.114,.151,.117],[1.131,.153,.113]],TRIM,24)
	m.loft([[1.027,.172,.128],[1.051,.167,.125]],INK,24)
	m.loft([[1.034,.173,.129],[1.042,.171,.128]],BRASS,24)
	m.oval(Vector3(.058,1.038,.123),Vector3(.032,.031,.011),BRASS,0,8)
	m.oval(Vector3(.058,1.038,.131),Vector3(.019,.019,.008),TRIM,0,8)
	m.bind(chest)
	m.loft([[1.404,.093,.09],[1.454,.076,.072],[1.507,.068,.064]],INK)
	m.loft([[1.496,.071,.067],[1.506,.069,.065]],BRASS)
	for side: int in [-1,1]:
		m.bind(chest)
		# Crossing lapels on the curved jacket.
		var end := 1.30 if side<0 else 1.121
		var rows := []
		for i in 12:
			var t := i/11.0
			var y := lerpf(end,1.46,t)
			var x := side*((y-1.305)*.584-.036*smoothstep(1.406,1.46,y))
			var z := .111+.038*exp(-pow((y-1.307)/.08,2))-.063*pow((y-1.305)/.18,2)
			rows.append([y,.027,.011,z+side*.006-.009*smoothstep(1.387,1.46,y),x])
		m.loft(rows,TRIM,12)
		m.loft(rows,fabric,12,Vector3(-.019*side,0,.003))
		var suffix := "L" if side>0 else "R"
		var arm := rig.find_bone("Arm"+suffix)
		var elbow := rig.find_bone("Elbow"+suffix)
		m.bind(elbow,arm,1.107,.123)
		m.loft([[.821,.037,.043,.016,.282*side],[.91,.048,.052,.01,.28*side],
			[1.056,.064,.065,-.012,.27*side],[1.13,.054,.061,-.015,.264*side]],INK)
		if style=="Ranger":
			m.loft([[1.057,.065,.071,-.012,.27*side],[1.125,.069,.077,-.013,.264*side],
				[1.289,.077,.088,0,.227*side],[1.395,.06,.069,0,.192*side],[1.432,.012,.018,0,.156*side]],fabric)
			m.loft([[.825,.042,.048,.016,.282*side],[.931,.059,.066,.005,.28*side],
				[1.08,.074,.079,-.012,.27*side]],Color("644334"))
			for y in [.855,.969,1.051]:
				m.loft([[y,.076,.081],[y+.014,.076,.081]],BRASS,14,Vector3(.276*side,0,0))
			continue
		if style=="Oracle":
			m.loft([[.844,.107,.153,-.065,.291*side],[.929,.107,.129,-.051,.288*side],
				[1.108,.081,.092,-.025,.266*side],[1.307,.082,.093,0,.22*side],
				[1.383,.071,.081,0,.193*side],[1.44,.009,.016,0,.149*side]],fabric)
			m.loft([[.844,.109,.155,-.065,.291*side],[.906,.11,.14,-.054,.289*side]],INK)
			m.loft([[.891,.112,.149,-.06,.29*side],[.904,.112,.147,-.055,.29*side]],BRASS)
			continue
		m.loft([[.942,.084,.112,-.028,.289*side],[.985,.083,.104,-.021,.281*side],
			[1.085,.073,.092,-.022,.271*side],[1.134,.069,.079,-.015,.26*side],
			[1.236,.073,.082,0,.235*side],[1.343,.079,.084,0,.215*side],
			[1.392,.065,.076,0,.197*side],[1.423,.041,.048,0,.17*side],
			[1.436,.003,.006,0,.141*side]],LINEN)
		for h in [.943,.989]:
			m.loft([[h,.086,.115,-.027,.287*side],[h+.022,.085,.113,-.026,.285*side]],TRIM,16)
		m.loft([[.828,.041,.048],[.847,.042,.049]],BRASS,14,Vector3(.282*side,0,.016))
		if style=="Guard":
			m.bind(arm)
			for layer in 3:
				var p := Vector3((.213+.023*layer)*side,1.37-.052*layer,0)
				m.loft([[-.042,.111,.129],[.015,.105,.112],[.068,.077,.083],[.079,.002,.002]],INK,16,p)
				m.loft([[-.043,.113,.131],[-.029,.112,.129]],BRASS,16,p)
				m.oval(p+Vector3(0,-.006,.126),Vector3.ONE*.01,TRIM)
	m.bind(chest)
	match style:
		"Guard":
			for i in 4:
				var w := .173+i*.011
				var d := .165+i*.011
				var y := 1.11+i*.068
				m.loft([[y,w,d],[y+.083,w+.008,d-.002]],INK)
				m.loft([[y,w+.003,d+.003],[y+.012,w+.003,d+.003]],fabric)
				for side: int in [-1,1]:
					m.oval(Vector3(side*.074,y+.032,d*.9),Vector3.ONE*.009,BRASS)
		"Oracle":
			m.loft([[1.339,.211,.177],[1.422,.215,.134],[1.474,.081,.082]],INK,24)
			m.loft([[1.339,.212,.18],[1.353,.214,.175]],BRASS,24)
			m.oval(Vector3(0,1.346,.18),Vector3(.031,.057,.013),BRASS)
			m.oval(Vector3(0,1.346,.19),Vector3(.023,.036,.011),Color("3cb9b4"))
		"Ranger":
			m.loft([[1.365,.191,.16],[1.422,.216,.143],[1.505,.095,.102]],Color("37695b"),24)
			m.oval(Vector3(.069,1.398,.149),Vector3(.038,.034,.011),BRASS)
			m.oval(Vector3(.127,1.019,.118),Vector3(.076,.081,.049),Color("754831"))
			m.oval(Vector3(.127,1.043,.151),Vector3(.073,.038,.027),Color("965f37"))
	return m.finish()

static func mantle(rig: Skeleton3D,style: String,fabric: Color) -> ArrayMesh:
	var m := preload("res://avatar/detail.gd").new()
	m.bind(rig.find_bone("Cape"),rig.find_bone("Spine"),1.402,.055)
	if style!="Haori":
		var hem := .491 if style=="Oracle" else .831 if style=="Ranger" else .96
		var tint := Color("37695b") if style=="Ranger" else INK if style=="Guard" else fabric
		m.loft([[hem,.268,.033,-.286],[hem+.143,.251,.053,-.251],[1.158,.205,.053,-.191],
			[1.387,.204,.064,-.134],[1.446,.114,.054,-.086]],tint,24)
		m.loft([[hem+.023,.27,.042,-.285],[hem+.047,.27,.046,-.28]],BRASS,24)
		for i in 5:
			m.oval(Vector3(.061*(i-2),hem+.117,-.311),Vector3(.017,.054,.009),BRASS,(i-2)*.43)
		return m.finish()
	for side: int in [-1,1]:
		var h := .63 if side==1 else .765
		var d := float(side)
		var rows := []
		for i in 19:
			var t := i/18.0
			rows.append([lerpf(h,1.423,t),.12-.048*t,.018+.017*sin(PI*t),
				-.25+.16*t+.013*sin(6*t),d*(.149-.081*t+.012*cos(PI*2*t))])
		m.folds(rows,LINEN,40,7,.006,d)
		for i in 40:
			var j := m.colors.size()-rows.size()*40+i
			m.colors[j] = TRIM
			m.colors[j+40] = BRASS
		# Embroidered reeds in two contrasting threads.
		for i in range(-3,4):
			var pos := Vector3(.155*d,h+.063,-.275)
			m.sweep([pos,pos+Vector3(.006*i,.042,0),pos+Vector3(.018*i,.078,.017),
				pos+Vector3(.024*i,.142-.022*abs(i),.024)],.006,.003,BRASS if i%2 else TRIM)
		var knot := Vector3(0,1.049,-.228)
		m.sweep([knot,knot+Vector3(d*.152,.098,0),knot+Vector3(d*.197,-.058,.012),
			knot+Vector3(0,-.025,0)],.033,.017,TRIM,.88)
		m.sweep([knot,knot+Vector3(.117*d,-.092,0),knot+Vector3(.026*d,-.15,-.05),
			knot+Vector3(.149*d,-.251-.044*d,-.067)],.024,.007,TRIM,.54)
	m.oval(Vector3(0,1.047,-.229),Vector3(.037,.041,.029),BRASS)
	# Lacquered scabbard and wrapped grip on a diagonal back sling.
	m.bind(rig.find_bone("Cape"))
	var base := Vector3(.162,1.339,-.173)
	var axis := Basis(Vector3.RIGHT,.233)*Basis(Vector3.BACK,-.58)
	m.loft([[-.864,.004,.006],[-.84,.021,.019],[-.012,.028,.021],[0,.003,.003]],INK,12,base,axis)
	m.loft([[0,.021,.018],[.229,.018,.016],[.23,.001,.001]],TRIM,10,base,axis)
	for k in 7:
		for d in [-1,1]:
			var row := []
			for i in 4:
				var t := i/3.0
				row.append(base+axis*Vector3(d*(t-.5)*.038,.016+k*.028+t*.025,-.011-.01*sin(PI*t)))
			m.sweep(row,.004,.003,INK,1.,6)
	for y in [-.839,-.105,-.04,.018,.218]:
		var r := .029 if y<0 else .022
		m.loft([[y,r,r],[y+.014,r,r]],BRASS,10,base,axis)
	m.loft([[-.011,.063,.043],[.009,.064,.043],[.012,.017,.017]],BRASS,12,base,axis)
	return m.finish()

static func trousers(rig: Skeleton3D,style: String) -> ArrayMesh:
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
		if style=="Leggings":
			for h in [.688,.74]:
				m.loft([[h,.093,.11],[h+.034,.096,.11]],LEATHER,16,Vector3(x,0,0))
			continue
		if style=="Shinobi":
			m.loft([[.529,.071,.084],[.593,.113,.131],[.692,.126,.144],[.842,.103,.121],[.966,.091,.089]],Color("58405c"),16,Vector3(x,0,0))
			m.loft([[.523,.075,.087],[.563,.099,.113]],TRIM,16,Vector3(x,0,0))
			continue
		for i in 8:
			var a := TAU*i/8
			m.oval(Vector3(x+.091*sin(a),.774,.111*cos(a)),Vector3(.037,.203,.047),Color("313253"),0,8)
		m.loft([[.565,.136,.17],[.649,.13,.153],[.805,.113,.131],[.948,.104,.126],[.99,.076,.081]],Color("303151"),20,Vector3(x,0,0))
		m.loft([[.57,.137,.171],[.581,.137,.17]],BRASS,20,Vector3(x,0,0))
	return m.finish()

static func boots(rig: Skeleton3D,style: String) -> ArrayMesh:
	var m := Loft.new()
	for suffix in ["L","R"]:
		m.bind(rig.find_bone("Foot"+suffix))
		var p := Vector3(.1 if suffix=="L" else -.1,0,0)
		m.loft([[.002,.001,.001,.047],[.002,.063,.142,.047],[.029,.067,.148,.047],
			[.039,.065,.144,.047]],Color("382c28"),16,p)
		m.loft([[.033,.065,.143,.047],[.07,.066,.141,.047],[.088,.063,.132,.042],
			[.105,.061,.096,.018],[.145,.061,.073],[.18,.063,.073],[.181,.049,.057]],LINEN if style=="Tabi" else LEATHER,16,p)
		m.bind(rig.find_bone("Foot"+suffix),rig.find_bone("Knee"+suffix),.132,.064)
		if style=="Tabi":
			for side in [-1,1]:
				m.oval(p+Vector3(.024*side,.081,.108),Vector3(.015,.025,.079),TRIM,side*.4)
			m.loft([[.115,.065,.082],[.215,.068,.083],[.237,.061,.073]],LINEN,16,p)
			m.loft([[.186,.071,.086],[.203,.071,.086]],TRIM,16,p)
			continue
		if style=="Greaves":
			m.loft([[.121,.066,.082],[.252,.071,.075],[.446,.086,.093],[.502,.078,.084]],INK,16,p)
			for i in 4:
				var y := .137+i*.086
				m.loft([[y,.082,.096],[y+.061,.09,.102],[y+.086,.078,.092]],Color("53556d"),10,p)
				m.loft([[y,.085,.1],[y+.011,.085,.1]],BRASS,10,p)
			continue
		m.loft([[.115,.063,.081],[.17,.066,.076],[.245,.063,.07,-.008],[.335,.076,.087,-.014],
			[.432,.081,.09,-.009],[.444,.068,.076,-.009]],LEATHER,14,p)
		m.loft([[.383,.083,.095,-.012],[.445,.084,.096,-.008]],TRIM,14,p)
		m.loft([[.427,.085,.096,-.009],[.439,.085,.097,-.008]],BRASS,14,p)
		for i in 5:
			for side in [-1,1]:
				m.oval(p+Vector3(0,.201+i*.039,.069),Vector3(.003,.031,.004),Color("bb8b5d"),side*.97,6)
	return m.finish()
