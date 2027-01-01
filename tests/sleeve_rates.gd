extends SceneTree
const Rates = preload("res://avatar/sleeve_rates.gd")
func _init() -> void:
	run()

func run() -> void:
	var p := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.UP])
	var edges := PackedVector3Array([Vector3(0,1,1),Vector3(1,2,1),Vector3(2,0,1)])
	var mass := PackedFloat32Array([1.,.5,1.])
	var shift := Vector3(0.,-.08,11./60.)
	var a := PackedVector3Array([Vector3.ZERO,Vector3(.05,.01,0),Vector3.UP*.02])
	var b := a.duplicate()
	var spin := a.duplicate()
	for i in 3:
		b[i]+=shift
		spin[i]=shift+Vector3.BACK.cross(p[i])*.12
	for steps in [a,b,spin]:
		Rates.relax(p,steps,mass,edges,.4)
	for i in 3:
		if (b[i]-a[i]-shift).length()>1e-6 or (spin[i]-shift-Vector3.BACK.cross(p[i])*.12).length()>1e-6:
			return quit(1)
	if a[1].x>=.05 or (a[0]+a[1]*2.+a[2]-Vector3(.1,.04,0)).length()>1e-6:
		return quit(1)
	p.append(Vector3(0,-1,0))
	mass.append(1.)
	spin.append(shift+Vector3.BACK.cross(p[3])*.12)
	var hinge: Array[Vector4i] = [Vector4i(0,1,2,3)]
	var flat := PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.BACK*.1,Vector3.BACK*.1])
	var boosted := flat.duplicate()
	for i in 4:
		boosted[i]+=shift
	Rates.flex(p,flat,mass,hinge,.5)
	Rates.flex(p,boosted,mass,hinge,.5)
	Rates.flex(p,spin,mass,hinge,.5)
	for i in 4:
		if (boosted[i]-flat[i]-shift).length()>1e-6 or (spin[i]-shift-Vector3.BACK.cross(p[i])*.12).length()>1e-6:
			return quit(1)
	if absf(flat[2].z+flat[3].z-2.*flat[0].z-.1)>1e-6:
		return quit(1)
	var drag := Rates.pressure(shift,Vector3.BACK)
	if drag.dot(shift)>=0. or drag!=Rates.pressure(shift,Vector3.FORWARD) or Rates.pressure(shift,Vector3.RIGHT)!=Vector3.ZERO:
		return quit(1)
	print("PASS translation, spin, momentum, extension and hinge damping and two-sided air")
	quit()
