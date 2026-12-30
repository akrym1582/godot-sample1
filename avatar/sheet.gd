extends RefCounted

const Pattern = preload("res://avatar/cloth_pattern.gd")
var skirt: bool
var points := PackedVector3Array()
var prev := PackedVector3Array()
var pattern := PackedVector3Array()
var links: Array[Vector4] = []
var base := Vector3.ZERO
var previous_guide := PackedVector3Array()
var last_h := 0.

func _init(half := "") -> void:
	skirt = not half.is_empty()
	var source: Array = Pattern.SLEEVE
	if skirt: source = Pattern.SKIRT_L if half=="L" else Pattern.SKIRT_R
	for row in 5:
		for x in 5:
			var i := row*5+x
			pattern.append(source[i])
			if row==0: continue
			connect_pair(i-5,i,Pattern.STRUCTURE.x)
			if x>0:
				connect_pair(i-1,i,Pattern.STRUCTURE.y)
				connect_pair(i-6,i,Pattern.SHEAR)
				connect_pair(i-5,i-1,Pattern.SHEAR)
			if row>1: connect_pair(i-10,i,Pattern.BEND.x*(1.-row*.15))
			if x>1: connect_pair(i-2,i,Pattern.BEND.y*(1.-row*.15))

func connect_pair(a: int,b: int,k: float) -> void:
	links.append(Vector4(a,b,pattern[a].distance_to(pattern[b]),k))

func project() -> void:
	for link in links:
		var i := int(link.x)
		var j := int(link.y)
		var d := points[j]-points[i]
		d *= link.w*(1.-link.z/maxf(.00001,d.length()))
		if i<Pattern.PINS:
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

func solve(frame: Transform3D, anchors: PackedVector3Array, arm: Vector3, hand: Vector3, hip: Vector3, blade: Vector3, end: Vector3, left: bool, dt: float, opposite := Vector3.ZERO, other_knee := Vector3.ZERO) -> void:
	var travel := frame.origin-base
	base = frame.origin
	if points.is_empty() or dt<=0. or dt>.1 or points[2].distance_to(anchors[2])>.45:
		points = anchors.duplicate()
		prev = points.duplicate()
		previous_guide = anchors.duplicate()
		last_h = 0.
		return
	var steps := ceili(90.*dt)
	var h := dt/steps
	var ratio := h/maxf(last_h,.00001)
	var drift := travel/steps
	var pins := points.slice(0,Pattern.PINS)
	for sub in steps:
		var t := (sub+1.)/steps
		for i in 5: points[i] = pins[i].lerp(anchors[i],t)
		for i in range(5,25):
			var v := (points[i]-prev[i])*ratio
			prev[i] = points[i]+drift
			# Soft guidance carries the broad arm motion into the cloth.
			# Only the seam is kinematic. The hem has the most freedom.
			var goal := previous_guide[i].lerp(anchors[i],t)
			var seam_speed := (anchors[i]-previous_guide[i]-travel)/dt
			var depth := floorf(i*.2)*.25
			# The root stays fitted while the lower rows can coast.
			var stiffness := lerpf(405.,216.,depth) if skirt else lerpf(300.,128.,depth)
			var force := Vector3.DOWN*9.81+(goal-points[i])*stiffness
			# Damp motion out of the panel plane more than sliding down it.
			var across := points[i+1 if i%5<4 else i]-points[i-1 if i%5>0 else i]
			var normal := across.cross(points[i]-points[i-5]).normalized()
			var wind := (seam_speed.limit_length(3.)*.36-v/h).dot(normal)
			force += normal*clampf(wind*absf(wind)*1.25,-18.,18.)
			points[i] += drift+v.limit_length(5.*h)*exp(-7.5*h)+force*h*h
		for iteration in 2:
			project()
			for i in range(5,25):
				if skirt:
					# Here the first chain runs hip to knee to ankle.
					slide(i,opposite,other_knee,Pattern.LEG)
					slide(i,arm,hand,Pattern.LEG)
					slide(i,hand,hip,Pattern.KNEE)
				else:
					slide(i,arm,hand,Pattern.ARM)
					slide(i,hip+Vector3.DOWN*.28,hip+Vector3.UP*.23,Pattern.TORSO)
				if left: slide(i,blade,end,Pattern.BLADE)
		last_h = h
		ratio = 1.
	previous_guide = anchors.duplicate()
