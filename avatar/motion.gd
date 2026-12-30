extends RefCounted

# Phase follows surface travel. The ankle constraint compensates for
# transient changes of stride and turning within reach of each hip.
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
var hip_rotation := Quaternion.IDENTITY
var previous_speed := 0.
var push := 0.
var takeoff := 0.
var lift := 0.
var lead := 1.
var springs := {}
var gathering := false
var stop_time := 0.
var last_steps := {}
var stop_steps := {}
var support_side := "L"
var restart := {}
var handover := 1.
var pivot_load := 0.
var brake := 0.
var coast := 0.

class Plant:
	var held := false
	var offset := Vector3.ZERO
	var twist := 0.

var plants := {"L":Plant.new(),"R":Plant.new()}
var last_frame := Transform3D.IDENTITY
var release_step := 0.
var pivot_clearance := 0.
var relative := Transform3D.IDENTITY
var state := "Idle"

# Local angular displacements. Semi-implicit integration with a short
# bounded substep also works at 30 Hz physics and during long render frames.
func follow(key: String, target: Vector3, rate: float, damping: float, dt: float) -> Vector3:
	var pair: Array = springs.get(key,[Vector3.ZERO,Vector3.ZERO])
	var x: Vector3 = pair[0]
	var v: Vector3 = pair[1]
	var span := clampf(dt,0.,.1)
	var count := maxi(1,ceili(span*120.))
	var h := span/count
	for i in count:
		v += ((target-x)*rate*rate-v*(2.*rate*damping))*h
		x += v*h
	springs[key] = [x,v]
	return x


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
	if not grounded and not airborne and vertical>0.:
		lead = 1. if cos(TAU*phase)>0. else -1.
		takeoff = 1.
	airborne = not grounded
	landing = move_toward(landing,0.,dt*4.3)
	takeoff = move_toward(takeoff,0.,dt*6.)
	var sink := sin(PI*pow(landing,1.7))
	air = 0. if grounded else move_toward(air,smoothstep(-6.7,-2.6,vertical),dt*9.)
	lift = clampf(vertical/7.,-1.,1.)
	# Plant one leg while the other gathers, then take the final short
	# recovery step. Cache local sole targets so the controller can stop now.
	if grounded and speed<.02 and previous_speed>.35 and last_steps.size()==2 and air==0.:
		gathering = true
		stop_time = 0.
		stop_steps = last_steps.duplicate()
		support_side = "L" if stop_steps.L.y<=stop_steps.R.y else "R"
	# Interrupt a recovery step from the current boot positions. Choose
	# the supporting half-cycle instead of returning to the old dash phase.
	if gathering and speed>.02 and grounded:
		restart = last_steps.duplicate()
		var left_support: bool = restart.L.y<=restart.R.y
		var anchor: Vector4 = restart.L if left_support else restart.R
		phase = clampf(.265-anchor.z/1.3,.025,.39)+(0. if left_support else .5)
		handover = 0.
	if airborne or speed<.02:
		handover = 1.
	handover = minf(1.,handover+dt*6.8)
	if speed>.02 or airborne or stop_time>.32:
		gathering = false
	stop_time += dt
	# Anticipate the weight transfer under the chest while keeping the
	# physics body's immediate response to releasing or reversing the stick.
	var yaw_rate := absf(turn)/maxf(.001,dt)
	pivot_load = move_toward(pivot_load,smoothstep(4.,14.,yaw_rate),dt*8.)
	brake = lerpf(brake,clampf((previous_speed-speed)*.28,0.,1.),1.-exp(-19.*dt))
	var frame := rig.global_transform
	release_step = dt*6.
	pivot_clearance = .027*smoothstep(7.,14.,yaw_rate)
	relative = frame.affine_inverse()*last_frame
	last_frame = frame
	if previous_speed<.02 and speed>.02 and grounded and handover==1.:
		phase = .265
	var accel := (speed-previous_speed)/maxf(dt,.001)
	previous_speed = speed
	push = lerpf(push,clampf(accel/36.,-1.,1.),1.-exp(-16.*dt))
	sway = lerpf(sway,clampf(turn/maxf(.001,dt)*.052,-.55,.55),1.-exp(-13.*dt))
	amount = move_toward(amount,clampf(speed/1.6,0.,1.),dt*(7.5 if speed>0. else 4.2))
	run = move_toward(run,smoothstep(2.6,7.6,speed),dt*6.)
	var stride := lerpf(1.30,3.25,run)
	# Bound cadence as stride length catches up with a dash. Advancing
	# a walk-length step at 8 m/s swept a boot 26 cm in a single tick.
	var cadence := speed/(stride*maxf(amount,.15))
	if run>0. or speed>1.6:
		cadence = minf(cadence,lerpf(2.15/1.30,8./3.25,run))
	phase = fposmod(phase+cadence*dt*(1.-air),1.)
	state = "Jump" if airborne else ("Land" if landing>0. else ("Idle" if amount<.04 else ("Run" if run>.5 else "Walk")))
	var angle := TAU*phase
	var beat := cos(angle-.16)
	var support := sin(angle-.12)
	var drive := amount*(1.-air)
	var breath := sin(clock*2.33)
	# Lower after heel strike, rise as the body passes over the planted foot.
	var bounce := cos(2.*angle-.69)
	var crouch := .094*sink+.046*takeoff+.018*air+drive*lerpf(.039+.027*bounce,.054+.036*bounce,run)
	crouch += .032*pivot_load+.044*brake
	var shift := Vector3(.026*drive*support+.006*(1.-amount)*breath+.029*sway,-crouch,0.)
	hip_rotation = Quaternion.from_euler(Vector3(0,-.081*beat*drive,-.038*support*drive))
	rig.set_bone_pose_rotation(ids.Pelvis,hip_rotation)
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
	coast = lerpf(coast,drive*(.073+.18*run),1.-exp(-17.*dt))
	var lean := coast+.1*air+.15*sink+.12*push-.051*brake
	rotate("Spine",lean+.011*breath,.19*beat*drive+.31*sway,-.032*support*drive-.38*sway)
	rotate("Head",-lean*.68+.01*sin(clock*1.7),-.088*beat*drive+.024*sin(clock*1.17)+sway*.46)
	# Drag follows velocity. The exposed ends respond later to acceleration,
	# shoulder reversal, angular velocity and impact, then settle independently.
	var drag := .14*drive+.22*run+.20*push-.19*lift+.26*sink
	var hair := follow("Ponytail",Vector3(drag+.063*bounce*drive,-sway,.09*support*drive+sway),20.,.64,dt)
	rotate("Ponytail",clampf(hair.x,-.065,.69),hair.y,hair.z)
	var tip := follow("TailTip",Vector3(hair.x*.67-.24*lift+.14*push,0.,hair.z*.74),15.,.59,dt)
	rotate("TailTip",clampf(tip.x,-.12,.56),0.,clampf(tip.z,-.42,.42))
	for side in ["L","R"]:
		var sign_x := 1. if side=="L" else -1.
		var swing := sign_x*(cos(angle-.29)*drive+.64*lead*air*(.72+lift*.38))
		var arm := swing*(.38+.24*run)-lean+(.11-.26*lift)*air+.055*run
		var elbow := -.085-.23*drive-.50*run-.25*air+.105*swing
		# The scabbard crosses behind the left hip. Let the elbow open
		# before the backswing, keeping the hanging edge outside its path.
		var guard := smoothstep(-.72,.23,swing)*drive*(1.+1.85*maxf(sway,0.)) if side=="L" else 0.
		rotate("Arm"+side,arm,0.,.106*guard+sign_x*(.052*drive+(.43-.18*lift)*air+.013*breath))
		rotate("Elbow"+side,elbow)
		rotate("Hand"+side,.055*swing,.068*sign_x*drive)
		for finger in ["Index","Middle","Ring","Little"]:
			rotate(finger+".02."+side,0.,0.,-sign_x*(.16+.15*drive+.32*run))
		var sleeve := follow("Drape"+side,Vector3(.84*drag-.45*(arm+elbow),0.,-.13*sign_x*air-.29*sway),24.,.65,dt)
		rotate("Drape"+side,clampf(sleeve.x,-.32,1.06),0.,sleeve.z+.24*guard)
		var cuff := follow("Cuff"+side,Vector3(.35*sleeve.x-.16*swing+.16*push,0.,-.34*sway),16.,.63,dt)
		rotate("Cuff"+side,clampf(cuff.x,-.34,.54),0.,clampf(cuff.z,-.14,.14)+.11*guard)
		var hem := follow("Hem"+side,Vector3(.031*swing+.065*push-.045*lift,0.,sign_x*(.025*drive+.041*air)-.082*sway),21.,.57,dt)
		rotate("Hem"+side,hem.x,0.,hem.z)
		leg(side,left if side=="L" else right,shift,floor_rot)

# xyz is the ankle position, w is toe pitch. The two 53% planted
# intervals overlap at weight transfer. Only the dash has a flight phase.
func step_target(side: String, cycle: float, stride: float, floor_rot: Quaternion, drop: float) -> Vector4:
	var side_sign := 1. if side=="L" else -1.
	# Ground speed changes immediately. Shorten stance before the upper
	# body finishes blending so the planted leg stays within reach.
	var stance := lerpf(.53,.176,minf(1.,run*2.55))
	var t := clampf((cycle-stance)/(1.-stance),0.,1.)
	var up := sin(PI*t)
	up *= (1.+.12*run*(1.-up))*(1.-smoothstep(.977,1.,t))
	var z := stride*(stance*.5-cycle+smoothstep(.035,.965,t))
	var target: Vector3 = rest["Foot"+side]
	target.x = lerpf(target.x,side_sign*.105,amount)
	target.z = lerpf(target.z,z,amount*(1.-.42*pivot_load))
	# Heel -> flat -> toe. Roll about the boot's contact patch, not
	# the ankle centre. Use less roll at sprint cadence.
	var heel := .145*smoothstep(.68,.89,t)*(1.-smoothstep(.89,1.,t))
	var toe := .26*smoothstep(0.,.20,t)*(1.-smoothstep(.21,.69,t))
	var roll := (toe-heel)*amount*(1.-run)
	var pivot := Vector3(0.,-.098,.144 if roll>0 else -.047)
	target += pivot-Quaternion(Vector3.RIGHT,roll)*pivot
	target.y += amount*up*lerpf(.105+.021*cos(t*PI),.38,run)
	var pitch := roll+up*amount*(.17+.44*run)
	if gathering:
		var planted := side==support_side
		var u := smoothstep(.15,.32,stop_time) if planted else smoothstep(0.,.15,stop_time)
		var start: Vector4 = stop_steps[side]
		var shoe: Vector3 = rest["Foot"+side]
		var from := Vector3(start.x,start.y,start.z)
		if planted:
			from.y = move_toward(from.y,shoe.y,stop_time*2.5)
		target = from.lerp(shoe,u)
		target.y += sin(PI*u)*minf(.053,from.distance_to(shoe)*.22)
		pitch = start.w*(1.-u)
		if planted:
			pitch *= 1.-smoothstep(0.,.045,stop_time)
			target.y = maxf(target.y,shoe.y+.144*absf(pitch))
	if handover<1.:
		var start: Vector4 = restart[side]
		var ramp := smoothstep(0.,1.,handover)
		target.x = lerpf(start.x,target.x,ramp)
		target.z = lerpf(start.z,target.z,ramp)
		if cycle>stance:
			target.y = lerpf(start.y,target.y,ramp)
			pitch = lerpf(start.w,pitch,ramp)
			# A reversing step must clear the other boot during the pivot.
			target.y += pivot_clearance*sin(PI*handover)
	target = plant_foot(side,side_sign,target,cycle<=stance,t)
	last_steps[side] = Vector4(target.x,target.y,target.z,pitch)
	target = floor_rot*target-Vector3.UP*drop
	var front := side_sign*lead
	var jump := Vector3(side_sign*.13,.31+front*.048+.044*lift,front*(.3+.1*lift)-.065)
	target = target.lerp(jump,air)
	return Vector4(target.x,target.y,target.z,lerpf(pitch,.29+.13*lift,air))

func plant_foot(side: String, side_sign: float, target: Vector3, stance: bool, t: float) -> Vector3:
	# Recover the previous contact in this frame, including actual
	# translation and yaw. Release progressively as the leg lifts.
	var plant: Plant = plants[side]
	if not airborne and previous_speed>.02 and relative.origin.length_squared()<.09:
		if stance:
			if plant.held:
				var last: Vector4 = last_steps[side]
				var fixed := relative*Vector3(last.x,last.y,last.z)
				var yaw := relative.basis.get_euler().y
				var toe_yaw := plant.twist+yaw
				plant.twist = clampf(toe_yaw,-1.,1.)
				# Pivot about the ball of the boot once the ankle can no
				# longer turn with the floor.
				var ball := Vector3(0.,0.,.065)
				fixed += ball.rotated(Vector3.UP,toe_yaw)-ball.rotated(Vector3.UP,plant.twist)
				fixed.x = side_sign*clampf(side_sign*fixed.x,.036,.27)
				fixed.z = clampf(fixed.z,-.365,.365)
				fixed.y = target.y
				plant.offset = target.lerp(fixed,smoothstep(0.,.23,handover))-target
			else:
				plant.offset = Vector3.ZERO
				plant.twist = 0.
			target += plant.offset
			plant.held = true
		else:
			plant.held = false
			var weight := 1.-smoothstep(0.,.62,t)
			target += plant.offset*weight
			plant.twist = move_toward(plant.twist,0.,release_step)
	else:
		plant.held = not airborne and target.y-rest["Foot"+side].y<.003
		plant.offset = Vector3.ZERO
		plant.twist = move_toward(plant.twist,0.,release_step)
	return target

func root_hip(side: String) -> Vector3:
	return rest.Pelvis+hip_rotation*(rest["Thigh"+side]-rest.Pelvis)

func reach(side: String, goal: Vector4, shift: Vector3) -> float:
	var base := root_hip(side)
	var joint: Vector3 = rest["Knee"+side]
	var radius := joint.distance_to(rest["Thigh"+side])+joint.distance_to(rest["Foot"+side])-.002
	var xz := Vector2(base.x+shift.x-goal.x,base.z-goal.z)
	return goal.y+sqrt(maxf(0.,radius*radius-xz.length_squared()))-base.y

func leg(side: String, goal: Vector4, shift: Vector3, floor_rot: Quaternion) -> void:
	var thigh := "Thigh"+side
	var knee := "Knee"+side
	var foot := "Foot"+side
	var hip := root_hip(side)+shift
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
	rig.set_bone_pose_rotation(ids[thigh],hip_rotation.inverse()*a)
	rig.set_bone_pose_rotation(ids[knee],a.inverse()*b)
	rig.set_bone_pose_rotation(ids[foot],b.inverse()*floor_rot*Quaternion(Vector3.UP,plants[side].twist)*Quaternion(Vector3.RIGHT,goal.w))
