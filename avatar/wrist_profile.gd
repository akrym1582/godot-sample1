extends RefCounted
## Forearm-relative directions derived separately from each hand's bind geometry.
const FLEX_START := deg_to_rad(13.)
const FLEX_LIMIT := deg_to_rad(24.)
const EXTEND_START := deg_to_rad(19.)
const EXTEND_LIMIT := deg_to_rad(33.)
const DEVIATE_START := deg_to_rad(10.)
const DEVIATE_LIMIT := deg_to_rad(21.)
const TWIST_START := deg_to_rad(23.)
const TWIST_LIMIT := deg_to_rad(40.)

var pose: RefCounted
var hands := {}

func _init(space: RefCounted, joints: Dictionary) -> void:
	pose=space
	for side in ["L","R"]:
		var wrist: int=joints["Hand"+side]
		var elbow: int=joints["Elbow"+side]
		var hand: Transform3D=pose.get_bone_global_rest(wrist)
		var arm: Transform3D=pose.get_bone_global_rest(elbow)
		var index: Vector3=pose.get_bone_global_rest(joints["Index.01."+side]).origin
		var middle: Vector3=pose.get_bone_global_rest(joints["Middle.01."+side]).origin
		var little: Vector3=pose.get_bone_global_rest(joints["Little.01."+side]).origin
		var axis := (hand.origin-arm.origin).normalized()
		var lengthwise := (middle-hand.origin).normalized()
		var radial := (index-little).slide(lengthwise).normalized()
		var palmar := lengthwise.cross(radial).normalized()*(1. if side=="L" else -1.)
		var straight := Quaternion(lengthwise,axis)
		hands[side]={
			"wrist":wrist,"elbow":elbow,
			"hand_line":hand.basis.inverse()*lengthwise,"hand_palm":hand.basis.inverse()*palmar,
			"arm_radial":arm.basis.inverse()*(straight*radial),
			"arm_palm":arm.basis.inverse()*(straight*palmar)}

func measure(side: String) -> Dictionary:
	var data: Dictionary=hands[side]
	var hand: Transform3D=pose.get_bone_global_pose(data.wrist)
	var arm: Transform3D=pose.get_bone_global_pose(data.elbow)
	var axis := (hand.origin-arm.origin).normalized()
	var radial: Vector3=(arm.basis*data.arm_radial).slide(axis).normalized()
	var palm: Vector3=(arm.basis*data.arm_palm).slide(axis).normalized()
	var line: Vector3=(hand.basis*data.hand_line).normalized()
	var hand_palm: Vector3=(hand.basis*data.hand_palm).normalized()
	# Latitude towards the palm, plus deviation within the neutral palm plane.
	var flex := asin(clampf(line.dot(palm),-1.,1.))
	var deviation := atan2(line.dot(radial),line.dot(axis))
	var reference := Quaternion(axis,line)*palm
	var twist := atan2(line.dot(reference.cross(hand_palm)),reference.dot(hand_palm))
	return {"flex":flex,"deviation":deviation,"twist":twist,
		"basis":hand.basis,"axis":axis,"radial":radial,"palm":palm,"line":line}

func soft_limit(value: float, start: float, limit: float) -> float:
	var excess := maxf(0.,absf(value)-start)
	return signf(value)*(minf(absf(value),start)+(limit-start)*tanh(excess/(limit-start)))

func relax(side: String) -> void:
	var angles:=measure(side)
	var flex: float=angles.flex
	flex=soft_limit(flex,FLEX_START,FLEX_LIMIT) if flex>=0. else soft_limit(flex,EXTEND_START,EXTEND_LIMIT)
	var deviation:=soft_limit(angles.deviation,DEVIATE_START,DEVIATE_LIMIT)
	var line: Vector3=(angles.axis*cos(deviation)+angles.radial*sin(deviation))*cos(flex)+angles.palm*sin(flex)
	line=line.normalized()
	var swing:=Quaternion(angles.line,line)
	# The shortest swing carries the actual palm. Match its remaining roll
	# against the transported forearm palm to avoid a body-space bias.
	var target_palm: Vector3=Quaternion(angles.axis,line)*angles.palm
	var carried_palm: Vector3=swing*(angles.basis*hands[side].hand_palm)
	var roll:=atan2(line.dot(target_palm.cross(carried_palm)),target_palm.dot(carried_palm))
	var twist:=Quaternion(line,soft_limit(roll,TWIST_START,TWIST_LIMIT)-roll)
	var hand_rotation: Quaternion=angles.basis.get_rotation_quaternion()
	var id: int=hands[side].wrist
	var local: Quaternion=pose.get_bone_pose_rotation(id)
	pose.set_bone_pose_rotation(id,(local*hand_rotation.inverse()*twist*swing*hand_rotation).normalized())
