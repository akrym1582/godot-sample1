extends RefCounted
const INK := Color("242541")
const TRIM := Color("af2330")
const LINEN := Color("fff4de")
const BRASS := Color("d0a059")

static func mantle(rig: Skeleton3D) -> ArrayMesh:
	var m := preload("res://avatar/detail.gd").new()
	m.bind(rig.find_bone("Cape"),rig.find_bone("Spine"),1.402,.055)
	for side: int in [-1,1]:
		var h := .63 if side==1 else .765
		var d := float(side)
		var rows := []
		for i in 19:
			var t := i/18.0
			rows.append([lerpf(h,1.401,t),.12-.065*t,.018+.017*sin(PI*t),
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
