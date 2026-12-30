extends RefCounted

# Aoi 109. GLB bind coordinates in metres, shared by both LODs.
# Guard to tip: 12 degrees outward, 20 down. No scaling.
const MOUNT := Transform3D(
	Vector3(0.911634856, 0.207261781, -0.354914699),
	Vector3(-0.074900091, 0.932855974, 0.352377225),
	Vector3(0.404118628, -0.294656217, 0.865947948),
	Vector3(0.036019242, 0.114359542, -0.341264925))
# Grip, guard, then measured sections of the curved saya.
const POINTS := [
	Vector3(0.075947564, 1.159731958, 0.357290337),
	Vector3(0.097889847, 1.131076230, 0.258688180),
	Vector3(0.120877001, 1.101055943, 0.155390682),
	Vector3(0.125892380, 1.094506062, 0.132853046),
	Vector3(0.129869882, 1.088488755, 0.113049744),
	Vector3(0.148678235, 1.063953843, 0.033701130),
	Vector3(0.169726977, 1.030633209, -0.069100897),
	Vector3(0.204861986, 0.977556500, -0.226834658),
	Vector3(0.241765298, 0.912646925, -0.401548570),
	Vector3(0.274376346, 0.850790596, -0.556551906),
	Vector3(0.304667449, 0.780241544, -0.708834615)
]
const RADII := [.016,.022,.022,.022,.022,.022,.020,.019,.018,.017,.016]

static func fit(rig: Skeleton3D) -> void:
	var id := rig.find_bone("Katana")
	var hip := rig.find_bone("Pelvis")
	assert(id >= 0 and rig.get_bone_parent(id) == hip)
	var pose := rig.get_bone_global_rest(hip).affine_inverse() * MOUNT * rig.get_bone_global_rest(id)
	rig.set_bone_pose_position(id, pose.origin)
	rig.set_bone_pose_rotation(id, pose.basis.get_rotation_quaternion())

# Project only the free cloth. The wrapping at the obi remains seated.
static func push(p: Vector3, skirt: bool = false) -> Vector3:
	if p.x < .02 or p.x > .38 or p.y < .70 or p.y > 1.24 or p.z > .43 or p.z < -.78:
		return Vector3.ZERO
	var best := Vector3.ZERO
	var depth := 0.0
	for i in range(3 if skirt else 0, 10):
		var a: Vector3 = POINTS[i]
		var b: Vector3 = POINTS[i+1]
		if p.z > a.z+.055 or p.z < b.z-.055:
			continue
		var axis := b-a
		var u := clampf((p-a).dot(axis)/axis.length_squared(), 0., 1.)
		var delta := p-(a+axis*u)
		var radius := .038 if i == 2 else lerpf(RADII[i], RADII[i+1], u)
		var gap := radius + (.010 if skirt else .012) - delta.length()
		if gap <= depth:
			continue
		depth = gap
		if skirt:
			delta.x = minf(delta.x, -.005)
			delta.y = minf(delta.y, -.004)
		elif delta.is_zero_approx():
			delta = Vector3.RIGHT
		best = delta.normalized()*minf(gap*.65, .006 if skirt else .012)
	return best
