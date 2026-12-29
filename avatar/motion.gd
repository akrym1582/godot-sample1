extends RefCounted

# Gait phase measures surface travel. A foot moves backwards exactly
# one metre per metre travelled through the planted section of the cycle.
var rig: Skeleton3D
var ids := {}
var rest := {}
var phase := 0.
var clock := 0.
var amount := 0.
var run := 0.
var air := 0.
var landing := 0.
var airborne := false
var sway := 0.
var trail := 0.
var state := "Idle"

func _init(skeleton: Skeleton3D) -> void:
	rig = skeleton
	for i in rig.get_bone_count():
		var key := rig.get_bone_name(i)
		ids[key] = i
		rest[key] = rig.get_bone_global_rest(i).origin

func rotate(key: String, pitch: float, yaw:=0., roll:=0.) -> void:
	rig.set_bone_pose_rotation(ids[key],Quaternion.from_euler(Vector3(pitch,yaw,roll)))

func update(dt: float, speed: float, vertical: float, grounded: bool, normal: Vector3, turn: float) -> void:
	clock += dt
	if grounded and airborne:
		landing = 1.
	airborne = not grounded
	landing = move_toward(landing,0.,dt*4.8)
	air = 0. if grounded else move_toward(air,smoothstep(-6.7,-4.,vertical),dt*10.)
	amount = move_toward(amount,clampf(speed/1.6,0.,1.),dt*8.)
	run = move_toward(run,smoothstep(2.6,7.6,speed),dt*6.)
	var stride := lerpf(1.30,3.25,run)
	phase = fposmod(phase+speed*dt*(1.-air)/(stride*maxf(amount,.15)),1.)
	state = "Jump" if airborne else ("Land" if landing>0. else ("Idle" if amount<.04 else ("Run" if run>.5 else "Walk")))
	var beat := cos(TAU*phase)
	var drive := amount*(1.-air)
	var breath := sin(clock*2.33)
	var crouch := .102*landing + .045*air + drive*lerpf(.035+.04*beat*beat,.058+.024*beat*beat,run)
	var shift := Vector3(-.017*drive*beat,-crouch,0.)
	# The body origin sits above steep ground because the capsule has
	# a rounded base. Use the same tangent plane for both shoes.
	var floor_rot := Quaternion(Vector3.UP,normal)
	var sole_drop := .42*(1./maxf(normal.y,.7)-1.)
	shift.y -= sole_drop
	var left := step_target("L",phase,stride,floor_rot,sole_drop)
	var right := step_target("R",fposmod(phase+.5,1.),stride,floor_rot,sole_drop)
	# Sink only as far as needed to reach the downhill ankle.
	shift.y = minf(shift.y,minf(reach("L",left,shift),reach("R",right,shift)))
	rig.set_bone_pose_position(ids.Pelvis,rest.Pelvis+shift)
	# Positive X pitch brings the shoulders forward (+Z).
	var lean := drive*(.075+.18*run)+.13*air+.17*landing
	sway = lerpf(sway,clampf(turn,-.36,.36),1.-exp(-10.*dt))
	trail = lerpf(trail,.12*drive+.24*run+clampf(-vertical*.064,-.14,.48)+.42*landing,1.-exp(-9.*dt))
	rotate("Spine",lean+.012*breath,.11*beat*drive,-.05*beat*drive-sway*.33)
	rotate("Head",-lean*.67+.012*sin(clock*1.7),-.08*beat*drive+.028*sin(clock*1.17)+sway*.38)
	rotate("Ponytail",trail+.04*sin(clock*3.1)+.065*drive*sin(TAU*phase*2.-.8),-sway,.11*drive*sin(TAU*phase-.8)+sway)
	for side in ["L","R"]:
		var sign_x := 1. if side=="L" else -1.
		var swing := sign_x*beat*drive
		rotate("Arm"+side,swing*(.42+.23*run)-lean+.06*air,0.,sign_x*(.04*drive+.48*air+.016*breath))
		rotate("Elbow"+side,-.24*drive-.48*run-.22*air)
		rotate("Drape"+side,1.1*trail-.05*swing,0.,-.21*sign_x*air)
		leg(side,left if side=="L" else right,shift,floor_rot)

# xyz is the ankle position, w is toe pitch. The two 53% planted
# intervals overlap at weight transfer. Only the dash has a flight phase.
func step_target(side: String, cycle: float, stride: float, floor_rot: Quaternion, drop: float) -> Vector4:
	var side_sign := 1. if side=="L" else -1.
	var stance := lerpf(.53,.176,run)
	var t := clampf((cycle-stance)/(1.-stance),0.,1.)
	var up := sin(PI*t)
	var z := stride*(stance*.5-cycle+smoothstep(.035,.965,t))
	var target: Vector3 = rest["Foot"+side]
	target.x = lerpf(target.x,side_sign*.105,amount)
	target.z = lerpf(target.z,z,amount)
	target.y += amount*up*(.106+.274*run)
	target = floor_rot*target-Vector3.UP*drop
	target = target.lerp(Vector3(side_sign*.136,.33,.24 if side=="L" else -.42),air)
	return Vector4(target.x,target.y,target.z,up*amount*(.19+.43*run)+.28*air)

func reach(side: String, goal: Vector4, shift: Vector3) -> float:
	var base: Vector3 = rest["Thigh"+side]
	var joint: Vector3 = rest["Knee"+side]
	var radius := base.distance_to(joint)+joint.distance_to(rest["Foot"+side])-.002
	var xz := Vector2(base.x+shift.x-goal.x,base.z-goal.z)
	return goal.y+sqrt(maxf(0.,radius*radius-xz.length_squared()))-base.y

func leg(side: String, goal: Vector4, shift: Vector3, floor_rot: Quaternion) -> void:
	var thigh := "Thigh"+side
	var knee := "Knee"+side
	var foot := "Foot"+side
	var hip: Vector3 = rest[thigh]+shift
	var upper: Vector3 = rest[knee]-rest[thigh]
	var lower: Vector3 = rest[foot]-rest[knee]
	var delta := Vector3(goal.x,goal.y,goal.z)-hip
	var axis := delta.normalized() if delta.length_squared()>1.e-10 else Vector3.DOWN
	var length := clampf(delta.length(),absf(upper.length()-lower.length())+.00001,upper.length()+lower.length()-.00001)
	var projection := (upper.length_squared()-lower.length_squared()+length*length)/(2.*length)
	var pole := Vector3.BACK if absf(axis.z)<.999 else Vector3.UP
	var bend := pole.slide(axis).normalized()
	var shin := axis*projection+bend*sqrt(maxf(0.,upper.length_squared()-projection*projection))
	var a := Quaternion(upper.normalized(),shin.normalized())
	var b := Quaternion(lower.normalized(),(axis*length-shin).normalized())
	rig.set_bone_pose_rotation(ids[thigh],a)
	rig.set_bone_pose_rotation(ids[knee],a.inverse()*b)
	rig.set_bone_pose_rotation(ids[foot],b.inverse()*floor_rot*Quaternion(Vector3.RIGHT,goal.w))
