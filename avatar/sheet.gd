extends RefCounted

# Each row runs from the rear selvage to the wrist side. A taper in
# pattern space preserves the existing narrow point at the hem.
const WIDTH := [.185,.19,.176,.128,.076]
const STEP := .10
var points := PackedVector3Array()
var prev := PackedVector3Array()
var pattern := PackedVector3Array()
var links: Array[Vector4] = []
var base := Vector3.ZERO
var last_h := 0.

func _init() -> void:
	for row in 5:
		for x in 5:
			pattern.append(Vector3(0.,-row*STEP,(x-2)*WIDTH[row]*.25))
			var i := row*5+x
			if row==0: continue
			connect_pair(i-5,i,.92)
			if x>0:
				connect_pair(i-1,i,.86)
				connect_pair(i-6,i,.38)
				connect_pair(i-5,i-1,.38)
			if row>1: connect_pair(i-10,i,.16)
			if x>1: connect_pair(i-2,i,.13)

func connect_pair(a: int,b: int,k: float) -> void:
	links.append(Vector4(a,b,pattern[a].distance_to(pattern[b]),k))

func project() -> void:
	for link in links:
		var i := int(link.x)
		var j := int(link.y)
		var d := points[j]-points[i]
		d *= link.w*(1.-link.z/maxf(.00001,d.length()))
		if i<5:
			points[j] -= d
		else:
			points[i] += d*.5
			points[j] -= d*.5

func slide(i: int,a: Vector3,b: Vector3,r: float) -> void:
	var centre := Geometry3D.get_closest_point_to_segment(points[i],a,b)
	var d := points[i]-centre
	if d.length_squared()>=r*r: return
	var normal := d.normalized() if not d.is_zero_approx() else Vector3.RIGHT
	points[i] = centre+normal*r
	var v := points[i]-prev[i]
	prev[i] = points[i]-v.slide(normal)*.73

func solve(frame: Transform3D, anchors: PackedVector3Array, arm: Vector3, hand: Vector3, hip: Vector3, blade: Vector3, end: Vector3, left: bool, dt: float) -> void:
	var travel := frame.origin-base
	base = frame.origin
	if points.is_empty() or dt<=0. or dt>.1 or points[2].distance_to(anchors[2])>.45:
		points = anchors.duplicate()
		prev = points.duplicate()
		last_h = 0.
		return
	var steps := ceili(90.*dt)
	var h := dt/steps
	var ratio := h/maxf(last_h,.00001)
	var drift := travel/steps
	var pins := points.slice(0,5)
	for sub in steps:
		var t := (sub+1.)/steps
		for i in 5: points[i] = pins[i].lerp(anchors[i],t)
		for i in range(5,25):
			var v := (points[i]-prev[i])*ratio
			prev[i] = points[i]+drift
			# Soft guidance carries the broad arm motion into the cloth.
			# Only the seam is kinematic. The hem has the most freedom.
			var goal := anchors[i]-travel*(1.-t)
			var force := Vector3.DOWN*9.81+(goal-points[i])*(265.-i*5.)
			points[i] += drift+v.limit_length(5.*h)*exp(-9.*h)+force*h*h
		for iteration in 2:
			project()
			for i in range(5,25):
				slide(i,arm,hand,.057)
				slide(i,hip+Vector3.DOWN*.28,hip+Vector3.UP*.23,.196)
				if left: slide(i,blade,end,.052)
		last_h = h
		ratio = 1.
