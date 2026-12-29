extends RefCounted

# Gait phase measures horizontal travel. A foot moves backwards exactly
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
	air = move_toward(air,0. if grounded else 1.,dt*10.)
	amount = move_toward(amount,clampf(speed/1.6,0.,1.),dt*8.)
	run = move_toward(run,smoothstep(4.,7.6,speed),dt*6.)
	var stride := lerpf(1.8,3.25,run)
	phase = fposmod(phase+speed*dt*(1.-air)/stride,1.)
	state = "Jump" if airborne else ("Land" if landing>0. else ("Idle" if amount<.04 else ("Run" if run>.5 else "Walk")))
	var beat := cos(TAU*phase)
	var drive := amount*(1.-air)
	var breath := sin(clock*2.33)
	var crouch := .102*landing + .045*air + drive*(.058+.024*beat*beat)
	var shift := Vector3(-.017*drive*beat,-crouch,0.)
	rig.set_bone_pose_position(ids.Pelvis,rest.Pelvis+shift)
	# Positive X pitch brings the shoulders forward (+Z).
	var lean := drive*(.075+.18*run)+.13*air+.17*landing
	sway = lerpf(sway,clampf(turn,-.36,.36),1.-exp(-10.*dt))
	trail = lerpf(trail,.12*drive+.24*run+clampf(-vertical*.064,-.14,.48)+.42*landing,1.-exp(-9.*dt))
	rotate("Spine",lean+.012*breath,.11*beat*drive,-.05*beat*drive-sway*.33)
	rotate("Head",-lean*.67+.012*sin(clock*1.7),-.08*beat*drive+.028*sin(clock*1.17)+sway*.38)
	rotate("Ponytail",trail+.04*sin(clock*3.1)+.065*drive*sin(TAU*phase*2.-.8),-sway,.11*drive*sin(TAU*phase-.8)+sway)
	var normal_rot := Quaternion(Vector3.UP,normal)
	for side in ["L","R"]:
		var sign_x := 1. if side=="L" else -1.
		var swing := sign_x*beat*drive
		rotate("Arm"+side,swing*(.42+.23*run)-lean+.06*air,0.,sign_x*(.04*drive+.48*air+.016*breath))
		rotate("Elbow"+side,-.24*drive-.48*run-.22*air)
		rotate("Drape"+side,1.1*trail-.05*swing,0.,-.21*sign_x*air)
		var cycle := fposmod(phase+(.5 if side=="R" else 0.),1.)
		leg(side,cycle,stride,shift,normal_rot,sign_x)

func leg(side: String, cycle: float, stride: float, shift: Vector3, floor_rot: Quaternion, side_sign: float) -> void:
	var thigh := "Thigh"+side
	var knee := "Knee"+side
	var foot := "Foot"+side
	var hip: Vector3 = rest[thigh]+shift
	var upper: Vector3 = rest[knee]-rest[thigh]
	var lower: Vector3 = rest[foot]-rest[knee]
	var stance := lerpf(.32,.176,run)
	var step := stride*stance
	var t := clampf((cycle-stance)/(1.-stance),0.,1.)
	var up := sin(PI*t)
	var z := step*.5-cycle*stride if cycle<stance else step*.5-cycle*stride+stride*smoothstep(.035,.965,t)
	var target: Vector3 = rest[foot]
	target.x = lerpf(target.x,side_sign*.105,amount)
	target.z = lerpf(target.z,z,amount)
	target.y += amount*up*(.15+.23*run)
	target = floor_rot*target
	target = target.lerp(Vector3(side_sign*.136,.33,.24 if side=="L" else -.42),air)
	var delta := target-hip
	var axis := delta.normalized()
	var length := minf(delta.length(),upper.length()+lower.length()-.00001)
	var projection := (upper.length_squared()-lower.length_squared()+length*length)/(2.*length)
	var bend := Vector3.BACK.slide(axis).normalized()
	var shin := axis*projection+bend*sqrt(maxf(0.,upper.length_squared()-projection*projection))
	var a := Quaternion(upper.normalized(),shin.normalized())
	var b := Quaternion(lower.normalized(),(axis*length-shin).normalized())
	rig.set_bone_pose_rotation(ids[thigh],a)
	rig.set_bone_pose_rotation(ids[knee],a.inverse()*b)
	rig.set_bone_pose_rotation(ids[foot],b.inverse()*floor_rot*Quaternion(Vector3.RIGHT,up*amount*(.24+.38*run)+.28*air))
