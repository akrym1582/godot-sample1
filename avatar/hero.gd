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
			# Relax the fingertips inward rather than holding both palms flat.
			var curl := 1.-smoothstep(.649,.759,p.y)
			# Cup the palm and stagger distal joints across the little finger.
			var outer := 1.-smoothstep(-.029,.027,p.z)
			p.y += (.011+.017*outer)*curl
			p.z = lerpf(p.z,.008,.23*curl)
			p.x -= side*(.035+.007*outer)*curl
			p.z += .017*curl
			n = n.rotated(Vector3.BACK,-.48*side*curl)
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
			var t := (i+.2*sin(i*3.7))/12.0
			var x := side*(.086+.011*sin(PI*t))
			var start := Vector3(-.014+side*.005,1.747-.039*t,.026+.047*t)
			var a := Vector3(.088*side,1.787-.164*t,.017+.098*t)
			var b := Vector3(x*(1.38+.054*sin(i*1.67)),1.712-.116*t,-.132+.059*t)
			var end := Vector3(.023*side,1.733,-.112)
			m.sweep([start,a,b,end],.016+.01*cos(i*2.7),.004,HAIR.lightened(.011*(i%4)),.45,16,Vector3(side,.5,.1),i%2==1)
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
			m.sweep([Vector3(x*.82,1.698,.057),Vector3(x*1.21,1.62,.052),
				Vector3(x*.74,1.529,.068),Vector3(x*1.11,1.46+.021*i,.044)],
				.009-.0015*i,.005,HAIR.lightened(.021*i),.008,16,Vector3.BACK,i>1)
		# Follow the occipital curve up from the nape, covering the cap
		# with overlapping wisps that narrow into the tie.
		for i in 10:
			var f := i/9.
			var width := side*(.081-.045*f)
			m.sweep([Vector3(width*.77,1.608-.052*f,-.032-.043*f),
				Vector3(width*1.44,1.615-.048*f,-.112),
				Vector3(width*1.21,1.701+.025*f,-.152),
				Vector3(.017*side,1.753,-.124)],.014 if i%3 else .003,.004,
				HAIR.lightened(.014*(i%4)),.32,14,Vector3(side*.68,0,-1),true)
		# Long flat sections across the gathered side, varied root heights
		# and curvature so they do not read as evenly spaced ridges.
		for layer in 12:
			var u := layer/11.
			var wave := cos(3.71*layer)
			m.sweep([Vector3(side*(.072+.014*u),1.692-.061*u,.048-.059*u),
				Vector3(side*(.116+.005*wave),1.778-.192*u,.021-.091*u),
				Vector3(side*(.094+.007*sin(layer)),1.77-.086*u,-.132-.03*u),
				Vector3(.016*side,1.745,-.125)],.012+.008*wave,.0026,
				HAIR.lightened(.018+.014*wave),.14,14,Vector3(side,.2,-.3),true)
		for strand in 4:
			var u := float(strand)/3.
			m.sweep([Vector3(-.02,1.74,.073),Vector3(.076*side,1.753,.112),
				Vector3(.107*side,1.637-.061*u,.023),Vector3((.079+.017*u)*side,1.574-.066*u,.065)],
				.0014,.0007,HAIR.lightened(.038+u*.034),.02,14,Vector3.BACK,true)
	# Asymmetric, broken fringe leaves both eyes visible.
	for i in 7:
		var x := -.061+.017*i
		m.sweep([Vector3(-.018,1.74,.066),Vector3(x-.024,1.725,.119),Vector3(x-.004,1.668,.091),
			Vector3(x+.019+.011*sin(i),1.66-.019*sin(i*.84),.087)],.007+.0025*cos(4*i),.003,HAIR.lightened(.023*(i%4)),.01,12,Vector3.BACK,i%2==1)
	# Fine crossing strands break up the hard boundary of the fringe.
	for i in 18:
		var x := -.065+.0068*i
		m.sweep([Vector3(-.017,1.727,.078),Vector3(x-.027+.016*sin(i),1.708,.112),
			Vector3(x-.014*cos(i*.7),1.665,.098),Vector3(x+.018,1.66+.017*cos(2*i),.086)],
			.00061+.0003*sin(i),.00044,HAIR.lightened(.071),.014,12,Vector3.BACK,true)
	m.bind(rig.find_bone("Ponytail"),head,1.707,.071)
	for i in 21:
		var a := i*2.39996
		var r := sqrt(i/21.0)
		var x := r*cos(a)
		var z := r*sin(a)
		var tone := HAIR.lightened(.016*(i%5))
		var path := [Vector3(x*.012,1.747,-.119),Vector3(.066*x,1.901+.059*z,-.253),
			Vector3(-.111+.086*x,1.37,-.193+.078*z),Vector3(.039*x+.101,1.108+.095*z+.067*sin(i),-.348+.043*z)]
		m.sweep(path,.029 if i<11 else .008,.016 if i<11 else .004,tone,.006,24,Vector3.BACK,i%3!=0)
		if i>=12:
			path[1] += Vector3(.034*x,.015,.023*z)
			path[2] += Vector3(.059*x,.023,.052*z)
			path[3] += Vector3(.031*x,-.035,-.017)
			m.sweep(path,.0035,.0013,tone.lightened(.043),.003,20,Vector3.BACK,true)
	m.bind(head)
	m.oval(Vector3(0,1.751,-.132),Vector3(.042,.048,.037),RED)
	for y in [1.733,1.768]:
		m.oval(Vector3(0,y,-.134),Vector3(.043,.004,.035),GOLD)
	return m.finish()

static func jacket(rig: Skeleton3D) -> ArrayMesh:
	var m := Detail.new()
	var chest := rig.find_bone("Spine")
	var waist := rig.find_bone("Pelvis")
	# Continuous sleeve/shoulder topology. Blend the upper arm through the
	# shoulder seam and cuff, keeping the cross-over neckline on the spine.
	const CLOTH = preload("res://avatar/haori.tres")
	m.vertices = CLOTH.points.duplicate()
	m.normals = CLOTH.directions.duplicate()
	m.indices = CLOTH.near_faces.duplicate()
	m.distant = CLOTH.far_faces.duplicate()
	for idx in m.vertices.size():
		var v := m.vertices[idx]
		var side := "L" if v.x>0 else "R"
		var sleeve: float = CLOTH.makeup[idx].r
		# Tuck the unhemmed helper boundary inside the cuff. The sleeve
		# and its facing share the same blend across the bending elbow.
		var tuck := 1.-smoothstep(1.081,1.168,v.y)
		if sleeve>.5 and v.y<1.208:
			var axis := Vector3(signf(v.x)*(.264-.19*(v.y-1.107)),v.y,-.012)
			v = v.lerp(axis,.86*tuck)
			sleeve = lerpf(sleeve,1.,tuck)
		elif v.y<1.18:
			var gather := smoothstep(1.1,1.18,v.y)
			v.z *= lerpf(.73,1.,gather)
			v.x *= lerpf(.89,1.,gather)
		# Compress the woven cloth into the sash and the inside of each elbow.
		var drape := sin(77.*v.y+16.*absf(v.x)+6.*v.z)*.5+.5
		var bunch := (1.-smoothstep(1.15,1.31,v.y))*smoothstep(1.125,1.18,v.y)
		var crease := bunch*pow(drape,3.)
		v -= m.normals[idx]*crease*.008
		m.vertices[idx] = v
		var cuff := sleeve*(1.-smoothstep(1.009,1.215,v.y))
		var obi := (1.-sleeve)*(1.-smoothstep(.99,1.22,v.y))
		m.bones.append_array(PackedInt32Array([chest,waist,rig.find_bone("Arm"+side),rig.find_bone("Elbow"+side)]))
		var w := PackedFloat32Array([1.-sleeve-obi,obi,sleeve-cuff,cuff])
		# Quantize to the engine's UNORM16 format before packing four influences.
		var remaining := 65535
		for k in 3:
			var units := clampi(roundi(w[k]*65535),0,remaining)
			remaining -= units
			m.weights.append(float(units)/65535.)
		m.weights.append(float(remaining)/65535.)
		var dye := SILK.lerp(Color("c4ab92"),.24+.19*sin(v.y*35+v.x*7))
		var underarm := smoothstep(.085,.161,absf(v.x))*(1.-smoothstep(.162,.227,absf(v.x)))
		dye = dye.darkened(.17*crease+.18*underarm*(1.-smoothstep(1.26,1.38,v.y)))
		m.colors.append(dye)
	m.bind(waist,chest,1.12,.14)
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
	m.loft([[1.329,.009,.117,.0],[1.368,.046,.121],[1.417,.059,.095],[1.455,.069,.065],[1.469,.061,.058],[1.47,.049,.048]],NIGHT,32)
	m.loft([[1.461,.067,.063],[1.465,.065,.062]],GOLD,32)
	for s: int in [-1,1]:
		m.bind(chest)
		# Offset lapel layers along the surface with a fine gilded selvedge.
		for j in 4:
			var inset: float = [0.,.009,.018,.025][j]
			var dye: Color = [RED,GOLD,NIGHT,SILK][j]
			var path: Array = [Vector3(.052*s,1.46,.037),Vector3(.055*s,1.397,.109),
				Vector3(.0,1.339,.141),Vector3(-.006*s,1.329,.151)]
			if s>0:
				path = [Vector3(.055,1.46,.037),Vector3(.057,1.372,.139),Vector3(-.061,1.266,.194),Vector3(-.101,1.136,.081)]
			for k in 4:
				path[k] += Vector3(s*inset,0,-inset*.36)
			m.sweep(path,[.013,.003,.007,.009][j],.005 if j!=1 else .006,dye,.85,18)
		var suffix := "L" if s>0 else "R"
		var arm := rig.find_bone("Arm"+suffix)
		var elbow := rig.find_bone("Elbow"+suffix)
		# The outer sleeve hangs below the elbow. Roll the lining around
		# the opening, then pull the leading edge up clear of the wrist.
		m.bind(elbow,arm,1.112,.103)
		var edge := m.vertices.size()
		m.folds([[1.067,.058,.079,-.028,.274*s],[1.043,.076,.102,-.034,.274*s],
			[1.039,.084,.109,-.034,.274*s],[1.045,.086,.111,-.034,.274*s],
			[1.057,.085,.11,-.033,.274*s],[1.061,.085,.109,-.033,.274*s],
			[1.073,.084,.105,-.029,.273*s],[1.105,.083,.099,-.025,.269*s],
			[1.145,.079,.091,-.019,.259*s],[1.177,.076,.085,-.016,.249*s],
			[1.199,.067,.074,-.014,.242*s],[1.222,.054,.06,-.015,.238*s],
			[1.25,.039,.046,-.016,.233*s]],SILK,32,6,.014,s)
		for i in range(edge,m.vertices.size()):
			var row := floori((i-edge)/32.)
			var p := m.vertices[i]
			var hang := (1.-smoothstep(-.135,.04,p.z))*(1.-smoothstep(1.04,1.22,p.y))
			p.y -= .098*hang+.012*smoothstep(.02,.08,p.z)
			p.x += s*.016*hang
			m.vertices[i] = p
			if row<6:
				m.colors[i] = [NIGHT,NIGHT,RED,RED,GOLD,NIGHT][row]
			else:
				m.colors[i] = m.colors[i].darkened(.17*hang)
		m.relight(edge,32)
		m.folds([[.912,.044,.053,.006,.282*s],[.983,.058,.064,-.007,.28*s],
			[1.027,.069,.069,-.018,.278*s],[1.061,.062,.073,-.017,.275*s],
			[1.11,.059,.065,-.011,.267*s],[1.16,.055,.056,-.011,.254*s],
			[1.185,.019,.021,-.01,.249*s]],NIGHT,28,6,.005,s)
		m.loft([[1.139,.059,.062,-.011,.258*s],[1.163,.058,.061,-.011,.254*s],
			[1.167,.021,.023,-.011,.254*s]],RED,24)
		m.loft([[1.144,.060,.063,-.011,.257*s],[1.15,.06,.063,-.011,.256*s]],GOLD,24)
		m.bind(elbow)
		var p := Vector3(.282*s,0,.008)
		m.loft([[.809,.032,.041,.01],[.847,.037,.043,.009],[.94,.051,.058],
			[1.007,.069,.079,-.018],[1.03,.066,.073,-.019]],NIGHT,20,p)
		for i in 3:
			var y := .831+.074*i
			var r := .039+.014*i
			m.loft([[y,r,r+.01],[y+.012,r+.002,r+.013]],GOLD,20,p+Vector3(0,0,.006-.009*i))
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
		m.folds([[.578,.119,.144,.002,s*1.19],[.546,.128,.155,.002,s*1.19],
			[.542,.134,.16,.002,s*1.19],[.55,.136,.162,.002,s*1.19],
			[.582,.133,.161,.004,s*1.18],[.639,.125,.153,.001,s*1.15],
			[.73,.116,.144,-.003,s*1.12],[.798,.112,.142,.0,s*1.07],[.856,.105,.135,0,s],
			[.907,.099,.13,0,s],[.963,.086,.119,0,s*.9],[.985,.066,.094,0,s*.92]],Color("33304c"),48,8,.046,side*.51)
		for i in range(start,m.vertices.size()):
			var p := m.vertices[i]
			var height := p.y
			var a := (i-start)*TAU/48
			var hem := 1.-smoothstep(.54,.816,height)
			p.y += hem*(.042*sin(a)*side+.017*cos(3*a)+.007*sin(5*a))
			p.x += side*.038*hem*maxf(0.,side*sin(a))
			p.z += hem*(.025*cos(a)-.015)
			if (i-start)<96:
				m.colors[i] = NIGHT
			elif height<.551:
				m.colors[i] = GOLD if height<.547 else RED
			m.vertices[i] = p
		m.relight(start,48)
	return m.finish()

static func boots(rig: Skeleton3D) -> ArrayMesh:
	var m := Detail.new()
	for s: int in [-1,1]:
		var suffix := "L" if s>0 else "R"
		var foot := rig.find_bone("Foot"+suffix)
		var p := Vector3(.1*s,0,0)
		m.bind(foot)
		var toe := m.vertices.size()
		m.loft([[.002,.001,.001,.044],[.002,.057,.139,.044],[.015,.061,.141,.044],
			[.026,.06,.141,.044]],Color("251621"),20,p)
		m.loft([[.024,.06,.14,.044],[.035,.06,.143,.044],[.066,.057,.139,.041],
			[.076,.055,.119,.03],[.103,.051,.089,.013],[.131,.05,.076],
			[.164,.051,.071],[.178,.043,.056]],Color("3c2630"),20,p)
		# Taper the arch and tip, preserving the contact plane.
		for i in range(toe,m.vertices.size()):
			var v := m.vertices[i]
			var tip := smoothstep(.114,.184,v.z)
			var arch := exp(-pow((v.z-.016)/.041,2))
			v.x = p.x+(v.x-p.x)*(1.-.25*arch-.094*tip)-.006*s*tip
			v.y += .008*tip+.003*arch
			m.vertices[i] = v
		m.relight(toe,20)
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
