extends RefCounted
const Detail = preload("res://avatar/detail.gd")
const HAND = preload("res://avatar/hand.tres")
const SKIN := Color("eab297")
const SILK := Color("eee3ce")
const RED := Color("af2330")
const GOLD := Color("dfb76e")
const NIGHT := Color("212136")
const HAIR := Color("17141e")

static func hands(rig: Skeleton3D) -> ArrayMesh:
	var m := Detail.new()
	for side: int in [-1,1]:
		var suffix := "L" if side>0 else "R"
		var hand := rig.find_bone("Hand"+suffix)
		var elbow := rig.find_bone("Elbow"+suffix)
		var base := m.vertices.size()
		for i in HAND.points.size():
			var p: Vector3 = HAND.points[i]*Vector3(side,1,1)
			var n: Vector3 = HAND.directions[i]*Vector3(side,1,1)
			var w := smoothstep(.79,.862,p.y)
			m.vertices.append(p)
			m.normals.append(n)
			m.bones.append_array(PackedInt32Array([hand,elbow,0,0]))
			m.weights.append_array(PackedFloat32Array([1-w,w,0,0]))
			m.colors.append(SKIN.lerp(Color("ce7d70"),.39*(1-smoothstep(.658,.75,p.y))))
		for lod: int in [0,1]:
			var source: PackedInt32Array = HAND.near_faces if lod==0 else HAND.far_faces
			var dest := m.indices if lod==0 else m.distant
			for i in range(0,source.size(),3):
				dest.append(base+source[i])
				dest.append(base+source[i+2 if side>0 else i+1])
				dest.append(base+source[i+1 if side>0 else i+2])
	return m.finish()

static func mane(rig: Skeleton3D) -> ArrayMesh:
	var m := Detail.new()
	m.hair_uv = true
	var head := rig.find_bone("Head")
	m.bind(head)
	m.loft([[1.664,.081,.09,-.006],[1.684,.086,.099,-.006],[1.711,.087,.098,-.008],
		[1.735,.079,.094,-.012],[1.751,.065,.085,-.017],[1.762,.045,.062,-.021],
		[1.77,.009,.023,-.023]],HAIR,32)
	m.oval(Vector3(0,1.665,-.045),Vector3(.091,.106,.094),HAIR,0,22)
	m.oval(Vector3(0,1.705,-.091),Vector3(.069,.07,.063),HAIR,0,18)
	m.oval(Vector3(0,1.611,-.07),Vector3(.078,.081,.06),HAIR,0,20)
	for side: int in [-1,1]:
		# Locks sweep towards the knot from a side part, with shorter flyaways.
		for i in 13:
			var t := i/12.0
			var x := side*(.086+.011*sin(PI*t))
			var start := Vector3(-.019+side*.007,1.753-.056*t,.038+.043*t)
			var a := Vector3(.072*side,1.778-.121*t,.03+.081*t)
			var b := Vector3(x*1.29,1.702-.111*t,-.085+.079*t)
			var end := Vector3(.023*side,1.733,-.112)
			m.sweep([start,a,b,end],.018,.009,HAIR.lightened(.018*(i%4)),.55,16,Vector3(side,.5,.1),i%2==1)
		for i in 8:
			var t := i/7.0
			var x := side*(.068+.019*t)
			var path := [Vector3(-.022,1.714+.03*t,.075),
				Vector3(x*.85,1.704+.046*t,.119-.044*t),
				Vector3(x*1.27,1.645-.012*t,.047),
				Vector3(x*.88,1.582+.006*i,.038+.029*t)]
			m.sweep(path,.014,.008,HAIR.lightened(.016*(i%4)),.018,16,Vector3.BACK,i%2==1)
		for i in 5:
			var x := (.079+.004*i)*side
			m.sweep([Vector3(x*.82,1.698,.057),Vector3(x*1.3,1.62,.069),
				Vector3(x*.62,1.529,.091),Vector3(x*1.12,1.47+.017*i,.079)],
				.009-.0015*i,.005,HAIR.lightened(.021*i),.008,16,Vector3.BACK,i>1)
	# Asymmetric, broken fringe leaves both eyes visible.
	for i in 7:
		var x := -.042+.011*i
		m.sweep([Vector3(-.018,1.74,.066),Vector3(x,1.698,.109),Vector3(x+.014,1.681,.104),
			Vector3(x+.028+.008*sin(i),1.661-.019*sin(i*.74),.092)],.008,.003,HAIR.lightened(.022*(i%4)),.01,12,Vector3.BACK,i%2==1)
	m.bind(rig.find_bone("Ponytail"),head,1.707,.071)
	for i in 21:
		var a := i*2.39996
		var r := sqrt(i/21.0)
		var x := r*cos(a)
		var z := r*sin(a)
		var tone := HAIR.lightened(.016*(i%5))
		var path := [Vector3(x*.012,1.747,-.119),Vector3(.066*x,1.901+.059*z,-.253),
			Vector3(-.088+.068*x,1.41,-.225+.065*z),Vector3(.065*x+.074,1.14+.085*z+.05*sin(i),-.374+.068*z)]
		m.sweep(path,.021 if i<15 else .009,.014 if i<15 else .005,tone,.006,24,Vector3.BACK,i%3!=0)
	m.bind(head)
	m.oval(Vector3(0,1.751,-.132),Vector3(.042,.048,.037),RED)
	for y in [1.733,1.768]:
		m.oval(Vector3(0,y,-.134),Vector3(.043,.004,.035),GOLD)
	return m.finish()

static func jacket(rig: Skeleton3D) -> ArrayMesh:
	var m := Detail.new()
	var chest := rig.find_bone("Spine")
	var waist := rig.find_bone("Pelvis")
	m.bind(waist,chest,1.12,.14)
	m.folds([[.951,.176,.117],[1.063,.147,.106],[1.122,.146,.111],[1.146,.151,.109],
		[1.19,.145,.105],[1.228,.152,.114,.006],[1.28,.167,.124,.016],[1.305,.174,.129,.017],
		[1.34,.177,.124,.014],[1.372,.183,.113,.009],[1.397,.195,.093],
		[1.421,.168,.081],[1.444,.112,.073],[1.465,.071,.064]],SILK,48,9,.008)
	# Indigo obi over a deep red under-sash, finished with two braided cords.
	m.loft([[.929,.205,.151],[.954,.201,.146],[.993,.188,.141],[1.051,.164,.126],[1.116,.158,.118],
		[1.139,.158,.117],[1.146,.149,.109]],RED,40)
	m.loft([[.97,.198,.148],[1.016,.184,.139],[1.068,.169,.13],[1.112,.163,.124]],NIGHT,40)
	for y in [0.975,1.102]:
		var w := .199 if y<1 else .166
		var d := .149 if y<1 else .126
		m.loft([[y,w,d],[y+.006,w,d]],GOLD,40)
	for i in 4:
		var y := 1.035+i*.008
		m.loft([[y,.182,.141],[y+.005,.182,.141]],RED if i%2==0 else GOLD,36)
	for side: int in [-1,1]:
		m.sweep([Vector3(.0,1.05,.142),Vector3(.08*side,1.138,.14),Vector3(.096*side,1.015,.141),
			Vector3(.007*side,1.049,.149)],.01,.007,RED,.8)
		m.sweep([Vector3(0,1.051,.152),Vector3(.052*side,1.01,.147),Vector3(.101*side,.972,.144),
			Vector3(.092*side,.892,.138)],.005,.005,GOLD,.9)
		m.oval(Vector3(.092*side,.891,.138),Vector3(.011,.019,.012),GOLD)
	m.oval(Vector3(0,1.05,.158),Vector3(.036,.035,.011),GOLD)
	m.oval(Vector3(0,1.05,.167),Vector3(.023,.024,.009),Color("28665d"))
	m.bind(chest)
	m.loft([[1.354,.116,.128,.0],[1.417,.101,.095],[1.478,.073,.067],[1.487,.067,.061]],NIGHT,32)
	m.loft([[1.473,.076,.071],[1.48,.075,.07]],GOLD,32)
	for s: int in [-1,1]:
		m.bind(chest)
		# Offset lapel layers along the surface with a fine gilded selvedge.
		for j in 4:
			var inset: float = [0.,.009,.018,.025][j]
			var dye: Color = [RED,GOLD,NIGHT,SILK][j]
			var path: Array = [Vector3(.067*s,1.473,.04),Vector3(.055*s,1.397,.126),
				Vector3(.0,1.339,.156),Vector3(-.017*s,1.307,.137)]
			if s>0:
				path = [Vector3(.071,1.473,.039),Vector3(.057,1.372,.158),Vector3(-.061,1.266,.197),Vector3(-.101,1.125,.079)]
			for k in 4:
				path[k] += Vector3(s*inset,0,-inset*.36)
			m.sweep(path,[.013,.003,.007,.009][j],.006 if j!=1 else .009,dye,.85,18)
		var suffix := "L" if s>0 else "R"
		var arm := rig.find_bone("Arm"+suffix)
		var elbow := rig.find_bone("Elbow"+suffix)
		m.bind(elbow,arm,1.112,.103)
		m.folds([[.895,.056,.061,.006,.282*s],[.957,.059,.064,.006,.28*s],
			[1.021,.066,.072,-.014,.278*s],[1.073,.069,.077,-.018,.271*s],
			[1.12,.063,.071,-.015,.264*s],[1.178,.061,.075,-.013,.252*s],
			[1.263,.069,.08,-.003,.231*s],[1.331,.074,.083,0,.216*s],
			[1.375,.072,.081,0,.19*s],[1.402,.058,.062,0,.174*s],
			[1.423,.037,.034,0,.141*s],[1.431,.009,.019,0,.127*s]],SILK,36,7,.009,s)
		m.bind(elbow)
		var p := Vector3(.282*s,0,.008)
		m.loft([[.809,.032,.041,.01],[.847,.041,.047,.009],[.94,.059,.063],
			[1.007,.069,.079,-.018],[1.03,.066,.073,-.019]],NIGHT,20,p)
		for i in 3:
			var y := .831+.074*i
			var r := .042+.015*i
			m.loft([[y,r,r+.01],[y+.012,r+.002,r+.013]],GOLD,20,p+Vector3(0,0,.006-.009*i))
		m.bind(arm)
		var shoulder := Vector3(.208*s,1.346,0)
		for i in 2:
			var center := shoulder+Vector3(.019*s,-.045,0)*i
			m.loft([[-.024,.085,.101],[.006,.088,.105],[.046,.075,.092],[.073,.052,.061],[.081,.012,.016]],NIGHT,24,center)
			m.loft([[-.023,.087,.103],[-.015,.089,.105]],GOLD,24,center)
			m.oval(center+Vector3(.01*s,.003,.104),Vector3(.009,.009,.005),GOLD,0,8)
	return m.finish()

static func hakama(rig: Skeleton3D) -> ArrayMesh:
	var m := Detail.new()
	m.bind(rig.find_bone("Pelvis"))
	m.loft([[.812,.113,.1],[.885,.182,.123],[.932,.191,.127],[.964,.17,.103]],NIGHT,24)
	for side: int in [-1,1]:
		var suffix := "L" if side>0 else "R"
		var knee := rig.find_bone("Knee"+suffix)
		var thigh := rig.find_bone("Thigh"+suffix)
		var s := .1*side
		m.bind(knee,thigh,.53,.12)
		m.loft([[.14,.043,.059],[.305,.058,.068,-.014],[.448,.055,.068,-.01],
			[.529,.058,.07,.008],[.592,.061,.071],[.684,.072,.082],
			[.802,.082,.096],[.917,.093,.108],[.96,.068,.078]],Color("23202c"),18,Vector3(s,0,0))
		m.bind(thigh,rig.find_bone("Pelvis"),.935,.088)
		# Split panels folded from the waist. A narrower inside avoids knee contact.
		var start := m.vertices.size()
		m.folds([[.542,.123,.15,.002,s*1.19],[.55,.125,.152,.002,s*1.19],
			[.582,.123,.151,.004,s*1.18],[.639,.119,.148,.001,s*1.15],
			[.73,.116,.144,-.003,s*1.12],[.798,.112,.142,.0,s*1.07],[.856,.105,.135,0,s],
			[.907,.099,.13,0,s],[.963,.086,.119,0,s*.9],[.985,.066,.094,0,s*.92]],Color("33304c"),48,9,.028,side*.51)
		for i in range(start,m.vertices.size()):
			var p := m.vertices[i]
			var height := p.y
			p.y += (1.-smoothstep(.54,.816,height))*(.034*sin((i-start)*TAU/48)*side+.009*cos(5*(i-start)*TAU/48))
			if height<.551:
				m.colors[i] = GOLD if height<.547 else RED
			m.vertices[i] = p
	return m.finish()

static func boots(rig: Skeleton3D) -> ArrayMesh:
	var m := Detail.new()
	for s: int in [-1,1]:
		var suffix := "L" if s>0 else "R"
		var foot := rig.find_bone("Foot"+suffix)
		var p := Vector3(.1*s,0,0)
		m.bind(foot)
		m.loft([[.002,.001,.001,.044],[.002,.057,.139,.044],[.015,.061,.141,.044],
			[.026,.06,.141,.044]],Color("251621"),20,p)
		m.loft([[.024,.06,.14,.044],[.035,.06,.143,.044],[.066,.057,.139,.041],
			[.076,.055,.119,.03],[.103,.051,.089,.013],[.131,.05,.076],
			[.164,.051,.071],[.178,.043,.056]],Color("3c2630"),20,p)
		m.bind(foot,rig.find_bone("Knee"+suffix),.145,.068)
		m.loft([[.112,.053,.081],[.173,.057,.074],[.198,.055,.07,-.002],
			[.253,.061,.072,-.009],[.316,.069,.084,-.014],[.369,.074,.09,-.014],
			[.409,.073,.088,-.009],[.45,.067,.082,-.009],[.463,.061,.07]],NIGHT,24,p)
		for y in [.173,.197,.382,.414]:
			var r := .079 if y>.3 else .062
			m.loft([[y,r,r+.015],[y+.014,r,r+.015]],RED if y==.382 else Color("633736"),24,p+Vector3(0,0,-.01))
		m.loft([[.437,.075,.089,-.009],[.447,.073,.087,-.009]],GOLD,24,p)
		for i in 5:
			var y := .203+i*.035
			var z := .069+i*.002
			for a in [-1,1]:
				m.sweep([p+Vector3(.033*a,y,z-.009),p+Vector3(.016*a,y+.01,z+.006),
					p+Vector3(-.016*a,y+.019,z+.006),p+Vector3(-.033*a,y+.03,z-.008)],.003,.002,GOLD,.82,4)
	return m.finish()

static func comb(origin: Vector3) -> ArrayMesh:
	var m := Detail.new()
	m.anchor = origin
	var p := Vector3(.08,1.695,.064)
	# Layered lacquer petals, brass stamens and paired hanging chains.
	for i in 7:
		var a := i*TAU/7
		var d := Vector3(-sin(a),cos(a),0)
		m.sweep([p,p+d*.011+Vector3.BACK*.009,p+d*.026+Vector3.BACK*.01,p+d*.038],
			.008,.003,RED if i%2==0 else Color("cf453a"),.1,6)
		m.oval(p+d*.014+Vector3.BACK*.008,Vector3(.003,.01,.002),GOLD,a,6)
	m.oval(p+Vector3.BACK*.012,Vector3(.009,.009,.005),GOLD)
	m.oval(p+Vector3.BACK*.016,Vector3(.006,.006,.004),Color("308575"))
	for side in [-1,1]:
		var end := p+Vector3(.013*side,-.078+side*.013,.01)
		m.sweep([p,p.lerp(end,.25),p.lerp(end,.79),end],.0014,.0014,GOLD,.9,6)
		m.oval(end,Vector3(.004,.006,.004),GOLD)
		m.oval(end-Vector3.UP*.014,Vector3(.003,.014,.003),RED)
	return m.finish(false)
