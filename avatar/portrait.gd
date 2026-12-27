extends RefCounted
const SKIN := Color("ecb79c")
const Detail = preload("res://avatar/detail.gd")

const HeadData = preload("res://avatar/head_data.gd")
const DATA: HeadData = preload("res://avatar/head.tres")

static func face(head: int) -> ArrayMesh:
	var skin := SKIN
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
		var lip := exp(-pow((v.y-1.561)/.014,2)-pow(v.x/.028,4))*smoothstep(.053,.078,v.z)
		var cheek := exp(-pow((v.y-1.59)/.036,2)-pow((absf(v.x)-.046)/.022,2))
		v.y -= lip*(.0018*smoothstep(.003,.023,absf(v.x))+.46*(v.y-1.561))
		v.z += .0018*cheek*smoothstep(.01,.046,v.z)
		v.y += lip*(.00007+.00055*signf(v.x))*smoothstep(.008,.022,absf(v.x))
		v.x *= 1.-.048*exp(-pow((v.y-1.584)/.009,2)-pow(v.x/.018,4))*smoothstep(.06,.08,v.z)
		v.z -= .0012*exp(-pow(v.x/.012,2)-pow((v.y-1.59)/.009,2))
		m.vertices[idx] = v
		m.strands[idx] = Vector2(.5+v.x*5.,(1.75-v.y)/.27) if v.z>.026 else Vector2(4.,0.)
		var soften := smoothstep(.046,.075,v.z)*(.22+.32*lip)
		var forward := Vector3(6.*v.x,2.*(v.y-1.611),1.).normalized()
		m.normals[idx] = m.normals[idx].lerp(forward,soften).normalized()
		var color := skin.lerp(Color("c76159"),mask.g*.28)
		color = color.lerp(Color("773f41"),mask.b*.42)
		color = color.lerp(Color("aa4653"),mask.r*.68)
		m.colors.append(color.darkened(mask.a*.76))
		m.bones.append_array(PackedInt32Array([head,0,0,0]))
		m.weights.append_array(PackedFloat32Array([1,0,0,0]))
	# Occlude the open boundary behind the lip loops from oblique views.
	var seam := m.vertices.size()
	m.oval(Vector3(0,1.561,.077),Vector3(.023,.005,.003),Color("682c38"),0,16)
	for k in range(seam,m.vertices.size()):
		m.strands[k] = Vector2(4.,0.)
	for side: int in [-1,1]:
		var d := float(side)
		eye_surface(m,d,head)
		# Soft tapered brow and broken inner edge.
		for i in 7:
			var f := i/6.
			var rise := .0017*d+.0031*f
			var start := m.vertices.size()
			m.sweep([Vector3((.013+.006*f)*d,1.641+rise,.085+.001*f),
				Vector3(.028*d,1.643+rise,.088),
				Vector3(.042*d,1.649+rise*.34,.084),
				Vector3((.053+.003*f)*d,1.64+.002*f,.074)],.00044,.00046,Color("583935").darkened(.05*i),.12,10,Vector3.BACK,i%3!=0)
			for k in range(start,m.vertices.size()):
				m.strands[k] = Vector2(2.+d*.2,(m.vertices[k].y-1.6)*10.)
		var earring := m.vertices.size()
		m.oval(Vector3(.085*side,1.586,-.011),Vector3(.004,.014,.005),Color("cf4334"))
		for k in range(earring,m.vertices.size()):
			m.strands[k] = Vector2(4.,0.)
	return m.finish()

# Corneal patch, upper lid with lashes, lower lid with tear margin.
# Local x runs from the tear duct to the outer canthus on both sides.
static func eye_surface(m: Detail,d: float,head: int) -> void:
	for patch in 3:
		var base := m.vertices.size()
		for j in 7:
			var t := j/6.
			for i in 25:
				var x := i/12.-1.
				var arch := 1.-x*x
				var rim := .00144*x-.00025
				var top := rim+(.00436+.00024*d-.00077*x)*arch
				var bottom := rim-.00364*arch
				var y := lerpf(bottom-.00052,top+.00037,t)
				var z := .0801-.00445*x*x-.0022*x-.0028*pow(x,6)
				var uv := Vector2(-8.+x*d,y/.015)
				var tone := Color("c8bcb5").darkened(.26*pow(x,4))
				# Only the distant mesh and glTF use this baked iris.
				# The close-up shader replaces it with the moving pupil.
				var r := Vector2(x,y/.015-.027).length()
				if patch==0 and r<.455:
					tone = Color("22171c") if r<.21 else Color("603928")
				if patch>0:
					var upper := patch==1
					var edge := top if upper else bottom
					y = edge+(.0085 if upper else -.007)*t
					z += .0011+.00044*sin(t*PI)-.0054*t*t
					var travel := (bottom-top)*(.83 if upper else -.21)
					uv = Vector2(-3.+travel*70.*(1.-t),t)
					tone = SKIN.lerp(Color("91544d"),(.47 if upper else .46)*(1.-t))
					if j==0:
						tone = Color("41212a") if upper else Color("b7776c")
					elif j==1 and upper:
						tone = Color("643539")
					elif j==3 and upper:
						tone = Color("bc7966")
				z -= 25.*y*y
				m.vertices.append(Vector3(d*(.0312+.015*x),1.6249+y,z))
				m.normals.append(Vector3(d*(.52*x+.11),36.*y,1.).normalized())
				m.strands[m.colors.size()] = uv
				m.colors.append(tone)
				m.bones.append_array(PackedInt32Array([head,0,0,0]))
				m.weights.append_array(PackedFloat32Array([1,0,0,0]))
				if i<24 and j<6:
					var a := base+j*25+i
					var reverse := (d<0.) != (patch==2)
					quad(m.indices,a,1,reverse)
					if i%2==0 and j%2==0:
						quad(m.distant,a,2,reverse)

static func quad(dst: PackedInt32Array,a: int,step: int,reverse: bool) -> void:
	var b := a+step
	var c := a+25*step
	var e := c+step
	if reverse:
		dst.append_array(PackedInt32Array([a,b,c,b,e,c]))
	else:
		dst.append_array(PackedInt32Array([a,c,b,b,c,e]))
