extends RefCounted

# Directions are calibrated from the Traveler's wrist and three knuckles
# in the animation bind space, so the two hands may have different axes.
const INWARD_FLEX := deg_to_rad(6.)
const MAX_FLEX_CHANGE := deg_to_rad(24.)
const MAX_ROLL_CHANGE := deg_to_rad(15.)

var pose: RefCounted
var joints: Dictionary
var directions := {}
var enabled := "--original-jump-hands" not in OS.get_cmdline_user_args()

func _init(space: RefCounted, ids: Dictionary) -> void:
	pose = space
	joints = ids
	for side in ["L","R"]:
		var hand: Transform3D = pose.get_bone_global_rest(ids["Hand"+side])
		var middle: Vector3 = pose.get_bone_global_rest(ids["Middle.01."+side]).origin
		var index: Vector3 = pose.get_bone_global_rest(ids["Index.01."+side]).origin
		var little: Vector3 = pose.get_bone_global_rest(ids["Little.01."+side]).origin
		var fingers := (middle-hand.origin).normalized()
		var palm := fingers.cross(index-little).normalized()*(1. if side=="L" else -1.)
		var inverse := hand.basis.inverse()
		directions[side] = [inverse*fingers,inverse*palm]

func relax(side: String, weight: float) -> void:
	if not enabled or weight<=0.:
		return
	var id: int = joints["Hand"+side]
	var hand: Transform3D = pose.get_bone_global_pose(id)
	var elbow: Vector3 = pose.get_bone_global_pose(joints["Elbow"+side]).origin
	var forearm := (hand.origin-elbow).normalized()
	var inward := Vector3.LEFT if side=="L" else Vector3.RIGHT
	var across := inward.slide(forearm).normalized()
	var fingers: Vector3 = hand.basis*directions[side][0]
	var palm: Vector3 = hand.basis*directions[side][1]
	var flex := atan2(fingers.dot(across),fingers.dot(forearm))
	var response := weight*smoothstep(.10,.45,inward.slide(forearm).length())
	if response<=0.:
		return
	var crossing := asin(clampf(fingers.dot(inward),-1.,1.))-deg_to_rad(14.)
	var raised := smoothstep(1.08,1.42,hand.origin.y)
	var turn := clampf(maxf(flex-INWARD_FLEX,crossing*raised),0.,MAX_FLEX_CHANGE)
	var correction := Quaternion(forearm.cross(across).normalized(),-turn*response)
	fingers = correction*fingers
	palm = correction*palm
	# Rotate only when a raised hand presents the palm toward the body.
	# Turning around the fingers holds the wrist and the reach in place.
	var fall := Vector3.DOWN.slide(fingers)
	var roll := 0.
	if fall.length_squared()>.12:
		var facing_down := fall.normalized()
		var roll_delta := atan2(fingers.dot(palm.cross(facing_down)),palm.dot(facing_down))
		roll = clampf(roll_delta,-MAX_ROLL_CHANGE,MAX_ROLL_CHANGE)*response
		roll *= smoothstep(.28,.72,palm.dot(inward))*smoothstep(1.04,1.31,hand.origin.y)
	var local := hand.basis.get_rotation_quaternion()
	var rotation: Quaternion = pose.get_bone_pose_rotation(id)
	pose.set_bone_pose_rotation(id,(rotation*local.inverse()*Quaternion(fingers,roll)*correction*local).normalized())
