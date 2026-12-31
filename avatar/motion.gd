extends RefCounted
const Aoi = preload("res://avatar/aoi.gd")
const PoseSpace = preload("res://avatar/pose_space.gd")

# Phase follows surface travel. The ankle constraint compensates for
# transient changes of stride and turning within reach of each hip.
var rig: Skeleton3D
var pose_space: PoseSpace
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
var balance := Vector3.ZERO
var loaded := ""
var residual := Vector3.ZERO
var bearing := 0.
var pivot_leg := 0.
var spin := false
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


const ActionSet = preload("res://avatar/actions.gd")
var actions: ActionSet
var jump_wrists: RefCounted
var reach_depth := 0.
var arm_drive := 0.
var sprint := 0.

func _init(skeleton: Skeleton3D, coordinates: PoseSpace = null) -> void:
	rig = skeleton
	pose_space = coordinates if coordinates else PoseSpace.new(rig)
	for i in rig.get_bone_count():
		var key := pose_space.get_bone_name(i)
		ids[key] = i
		rest[key] = pose_space.get_bone_global_rest(i).origin

	if "--classic-motion" not in OS.get_cmdline_user_args():
		actions = ActionSet.new(rest.Pelvis)

func rotate(key: String, pitch: float, yaw:=0., roll:=0.) -> void:
	pose_space.set_bone_pose_rotation(ids[key],Quaternion.from_euler(Vector3(pitch,yaw,roll)))

# Hand-authored cyclic poses. Phase zero is ipsilateral foot contact.
# Upper arm pitch in world sagittal plane, elbow flexion, pelvic lead,
# shoulder counter-rotation. Right side samples the other half-stride.
const WALK := [
	Vector4(.48,-.19,.96,.92), Vector4(.35,-.23,.56,.73),
	Vector4(.12,-.34,-.08,.08), Vector4(-.13,-.45,-.74,-.66),
	Vector4(-.22,-.41,-.96,-.92), Vector4(-.09,-.33,-.56,-.73),
	Vector4(.19,-.26,.08,-.08), Vector4(.42,-.18,.74,.66)]
const DASH := [
	Vector4(.76,-.80,.55,.72), Vector4(.24,-1.08,-.25,-.14),
	Vector4(-.16,-1.29,-.84,-.87), Vector4(-.22,-1.19,-.95,-.97),
	Vector4(.05,-1.03,-.55,-.72), Vector4(.45,-.96,.25,.14),
	Vector4(.91,-.79,.84,.87), Vector4(1.01,-.65,.95,.97)]
# One step: impact, compression, mid-support, release, flight.
# Channels are hip descent (metres), forward chest pitch and rebound.
const LOAD := [
	Vector3(.052,.071,.0), Vector3(.061,.088,.7),
	Vector3(.047,.071,1.), Vector3(.028,.038,.38),
	Vector3(.015,.014,-.25), Vector3(.014,.005,-.65),
	Vector3(.025,.014,-.68), Vector3(.043,.046,-.36)]
# Heel contact, loading, rise over the ankle, transfer to the other foot.
# Descent and lateral travel in metres, sampled once per step.
const TRANSFER := [
	Vector2(.056,0.),Vector2(.059,.014),Vector2(.047,.028),Vector2(.031,.037),
	Vector2(.018,.041),Vector2(.015,.038),Vector2(.024,.029),Vector2(.042,.015)]
var arm_pose := [Vector2.ZERO,Vector2.ZERO]
var counter := 0.
var shoulder_lag := 0.
var clearance := 0.
var landing_approach := 0.

func sample_pose(cycle: float) -> Vector4:
	var u := cycle*8.
	var i := floori(u)
	var a: Vector4 = WALK[(i-1)&7].lerp(DASH[(i-1)&7],run)
	var b: Vector4 = WALK[i&7].lerp(DASH[i&7],run)
	var c: Vector4 = WALK[(i+1)&7].lerp(DASH[(i+1)&7],run)
	var d: Vector4 = WALK[(i+2)&7].lerp(DASH[(i+2)&7],run)
	return b.cubic_interpolate(c,a,d,u-i)

func update(dt: float, speed: float, vertical: float, grounded: bool, normal: Vector3, turn: float) -> void:
	clock += dt
	if grounded and airborne:
		landing = 1.
		if actions and actions.clips.has(&"Female1Touchdown") and speed>.35:
			# Resume the gait with the landing foot beginning its support.
			# The airborne phase may otherwise end in the dash's aerial gap.
			phase = .015 if lead<0. else .515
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
	if grounded and yaw_rate>7. and last_steps.size()==2 and (pivot_load<.05 or bearing*turn<=0.):
		# Select the low foot, or the forward brake during double support.
		var l: Vector4 = last_steps.L
		var r: Vector4 = last_steps.R
		pivot_leg = signf(l.z-r.z) if absf(l.y-r.y)<.008 else signf(r.y-l.y)
		spin = pivot_leg*turn>0.
	bearing = lerpf(bearing,clampf(turn/maxf(.001,dt*14.),-1.,1.),1.-exp(-22.*dt))
	pivot_load = move_toward(pivot_load,smoothstep(4.,14.,yaw_rate),dt*8.)
	brake = lerpf(brake,clampf((previous_speed-speed)*.28,0.,1.),1.-exp(-19.*dt))
	var frame := rig.global_transform
	release_step = dt*6.
	pivot_clearance = .027*smoothstep(7.,14.,yaw_rate)
	relative = frame.affine_inverse()*last_frame
	last_frame = frame
	# Carry visual weight in the new local basis. Ease it back in flight
	# during a dash, keeping the capsule and camera on the true path.
	balance = relative.basis*balance
	var contact := last_steps.size()==2 and minf(last_steps.L.y,last_steps.R.y)<.16
	var recover := .58*(1.-smoothstep(0.,.4,run)) if contact else .58
	var unwind := balance.move_toward(Vector3.ZERO,dt*recover)
	relative.origin += balance-unwind
	residual = Vector3.ZERO
	if previous_speed<.02 and speed>.02 and grounded and handover==1.:
		phase = .265
	var accel := (speed-previous_speed)/maxf(dt,.001)
	previous_speed = speed
	push = lerpf(push,clampf(accel/36.,-1.,1.),1.-exp(-16.*dt))
	sway = lerpf(sway,clampf(turn/maxf(.001,dt)*.052,-.55,.55),1.-exp(-13.*dt))
	var external_walk := actions!=null and actions.clips.has(&"Female1Walk") and speed<=2.15
	var full_walk := 1.35 if external_walk else 1.6
	amount = move_toward(amount,clampf(speed/full_walk,0.,1.),dt*(7.5 if speed>0. else 4.2))
	run = move_toward(run,smoothstep(2.6,7.6,speed),dt*6.)
	# At part stick, offset some of the shortening from amount so the beat slows too.
	# The same distance drives the ankle target and phase progression.
	var stroll := 1.-smoothstep(.35,1.6,speed)
	# Share the extra 3 m/s of Auto run between stride length and cadence.
	# Scale stance inversely so the loaded boot stays within reach.
	sprint = clampf((speed-8.01)/2.99,0.,1.) if actions else 0.
	var walk_stride := 1.5 if external_walk else 1.30+.42*stroll
	var stride := lerpf(walk_stride,3.25+.55*sprint,run)
	# Bound cadence as stride length catches up with a dash. Advancing
	# a walk-length step at 8 m/s swept a boot 26 cm in a single tick.
	var cadence := speed/(stride*maxf(amount,.15))
	var walk_max := lerpf(.66,.91,smoothstep(.3,1.35,speed)) if external_walk else 2.15/1.30
	cadence = minf(cadence,lerpf(walk_max,lerpf(8./3.25,11./3.8,sprint),run))
	var transfer := absf(bearing)*(1.-run)*amount

	var touchdown := airborne and actions!=null and actions.clips.has(&"Female1Touchdown") and speed>.35
	var approach := smoothstep(2.8,6.4,-vertical) if touchdown else 0.
	phase = fposmod(phase+cadence*dt*(1.-air)*(1.-approach),1.)
	if approach>landing_approach:
		# Bring the foot in ahead of impact so contact does not restart
		# the gait from an unrelated airborne phase.
		var support_phase := .015 if lead<0. else .515
		var blend := (approach-landing_approach)/maxf(1.-landing_approach,.001)
		phase = fposmod(phase+wrapf(support_phase-phase,-.5,.5)*blend,1.)
	landing_approach = approach
	state = "Jump" if airborne else ("Land" if landing>0. else ("Idle" if amount<.04 else ("Run" if run>.5 else "Walk")))
	var angle := TAU*phase
	var left_pose := sample_pose(phase)
	var right_pose := sample_pose(phase+.5)
	var beat := left_pose.z
	var u := fposmod(phase*16.,8.)
	var i := floori(u)
	var load_pose: Vector3 = LOAD[i].cubic_interpolate(LOAD[(i+1)&7],LOAD[(i-1)&7],LOAD[(i+2)&7],u-i)
	var support := sin(angle-.12)
	var drive := amount*(1.-air)
	var breath := sin(clock*2.33)
	# Lower after heel strike, rise as the body passes over the planted foot.
	var bounce := cos(2.*angle-.69)
	# Preserve foot placement and steering on both animation paths.
	var lateral: float
	var crouch: float
	if actions:
		actions.sample(self, vertical, dt)
		# Let the forearms join the stride gradually during the first step.
		arm_drive = move_toward(arm_drive, amount, dt * 2.5)
		crouch = -actions.offset.y
		lateral = actions.offset.x
	else:
		var before: Vector2 = TRANSFER[(i-1)&7]
		var after: Vector2 = TRANSFER[(i+2)&7]
		if i==0: before.y = -before.y
		if i>=6: after.y = -after.y
		var weight: Vector2 = TRANSFER[i].cubic_interpolate(TRANSFER[(i+1)&7],before,after,u-i)
		lateral = lerpf(.59*weight.y*(1. if phase<.5 else -1.),.019*support,run)*drive+.006*(1.-amount)*breath
		crouch = .132*sink+.090*smoothstep(.13,1.,takeoff)+.008*air+drive*lerpf(weight.x,load_pose.x+.014,run)
	if gathering:
		var settle := sin(PI*minf(stop_time/.32,1.))
		crouch += .022*settle
		lateral += (.022 if support_side=="L" else -.022)*settle*.59*(1.-run)*drive
	crouch += .032*pivot_load+.044*brake
	var shift := Vector3(lateral+.029*sway,-crouch,0.)
	shift.x += .024*pivot_leg*transfer
	hip_rotation = Quaternion.from_euler(Vector3(0,-.063*bearing-(.078+.027*run)*beat*drive,-lerpf(.020,.032,run)*support*drive))
	if actions:
		hip_rotation = Quaternion(Vector3.UP, -.063*bearing)*actions.rotations.Pelvis
	pose_space.set_bone_pose_rotation(ids.Pelvis,hip_rotation)
	# The body origin sits above steep ground because the capsule has
	# a rounded base. Use the same tangent plane for both shoes.
	var floor_rot := Quaternion(Vector3.UP,normal)
	var sole_drop := .42*(1./maxf(normal.y,.7)-1.)
	shift.y -= sole_drop
	var left := step_target("L",phase,stride,floor_rot,sole_drop)
	var right := step_target("R",fposmod(phase+.5,1.),stride,floor_rot,sole_drop)
	balance = balance.move_toward((unwind+residual).limit_length(.15),dt*lerpf(.48,2.55,smoothstep(0.,.38,handover)))
	# A shared correction for the overloaded leg would drag the other
	# planted sole. Give it an equal and opposite reach in double support.
	if plants.L.held and plants.R.held and residual.length_squared()>0.:
		var opposite := "R" if loaded=="L" else "L"
		var adjust := (unwind-balance).limit_length(dt*1.24)
		plants[opposite].offset += adjust
		last_steps[opposite] += Vector4(adjust.x,0.,adjust.z,0.)
		adjust = floor_rot*adjust
		var delta := Vector4(adjust.x,adjust.y,adjust.z,0.)
		if opposite=="L": left += delta
		else: right += delta
	# Sink only as far as needed to reach the downhill ankle.
	var ceiling := minf(reach("L",left,shift),reach("R",right,shift))
	# The ankle lock can require extra flexion during a rapid acceleration.
	# Release that correction over the next few ticks instead of popping up.
	var required := maxf(0., shift.y-ceiling)
	if actions and grounded and (run>.1 or external_walk):
		# Preserve reach while a planted contact releases. A walking donor
		# can have a larger reach change at toe-off than the authored cycle.
		var release := lerpf(35.,12.,actions.external_weight)
		var carried := reach_depth*exp(-dt*release)
		if external_walk:
			# Join the two reach constraints with a small rounded maximum.
			var delta_depth := required-carried
			var width := .005*actions.external_weight
			reach_depth = .5*(required+carried+sqrt(delta_depth*delta_depth+width*width))
		else:
			reach_depth = maxf(required,carried)
	else:
		reach_depth = required
	shift.y -= reach_depth
	pose_space.set_bone_pose_position(ids.Pelvis,rest.Pelvis+shift+floor_rot*balance)
	# Positive X pitch brings the shoulders forward (+Z).
	coast = lerpf(coast,drive*(.073+.253*run),1.-exp(-17.*dt))
	var impact := sink*.17+.082*takeoff
	shoulder_lag = lerpf(shoulder_lag,impact,1.-exp(-22.*dt))
	var lean := coast+.10*air+shoulder_lag+.12*push-.051*brake
	lean += drive*lerpf(.016*bounce,load_pose.y-.034,run)
	var roll := lerpf(.059,.072,run)*support*drive-.38*sway
	counter = lerpf(counter,(.201+.071*run)*left_pose.w*drive+.34*sway+.123*bearing,1.-exp(-42.*dt))
	if actions:
		var spine := actions.angles("Spine")
		lean = spine.x+.12*push-.051*brake
		roll = spine.z-.38*sway
		counter = spine.y+.34*sway+.123*bearing
	rotate("Spine",lean+(.011*breath if not actions else 0.),counter,roll)
	# Hold gaze near the travel heading while shoulders travel underneath.
	var gaze := Vector3(.026+.022*run+.01*sin(clock*1.7),.024*sin(clock*1.17)+sway*.54,-.12*sway)
	if actions:
		var look: Quaternion = actions.rotations.Pelvis*actions.rotations.Spine*actions.rotations.Head
		gaze = look.get_euler()+Vector3(0.,sway*.54,-.12*sway)
	var torso := hip_rotation*pose_space.get_bone_pose_rotation(ids.Spine)
	pose_space.set_bone_pose_rotation(ids.Head,torso.inverse()*Quaternion.from_euler(gaze))
	# Drag follows velocity. The exposed ends respond later to acceleration,
	# shoulder reversal, angular velocity and impact, then settle independently.
	var drag := .14*drive+.22*run+.20*push-.19*lift+.26*sink
	var hair := follow("Ponytail",Vector3(drag+.063*lerpf(bounce,load_pose.z,run)*drive,-sway,.09*support*drive+sway),20.,.64,dt)
	rotate("Ponytail",clampf(hair.x,-.065,.69),hair.y,hair.z)
	var tip := follow("TailTip",Vector3(hair.x*.67-.24*lift+.14*push,0.,hair.z*.74),15.,.59,dt)
	rotate("TailTip",clampf(tip.x,-.12,.56),0.,clampf(tip.z,-.42,.42))
	for side in ["L","R"]:
		var sign_x := 1. if side=="L" else -1.
		var key := left_pose if side=="L" else right_pose
		var swing := key.w*drive+sign_x*.64*lead*air
		var pitch := (key.x+.048*run+.028)*drive*(.98 if side=="L" else 1.02)
		pitch += sign_x*lead*air*(.49+.21*lift)-.21*takeoff+.22*sink
		var flex := lerpf(-.085,key.y,drive)-.47*air-.29*takeoff-.12*sink
		if actions:
			pitch = actions.angles("Arm"+side).x + actions.angles("Spine").x
			flex = actions.angles("Elbow"+side).x
			flex += .12*maxf(0.,amount-arm_drive)*(1.-run)*(1.-air)
		var slot := 0 if side=="L" else 1
		var smooth: Vector2 = arm_pose[slot].lerp(Vector2(pitch,flex),1.-exp(-34.*dt))
		arm_pose[slot] = smooth
		var arm := smooth.x-lean
		var elbow := smooth.y
		# The scabbard crosses behind the left hip. Let the elbow open
		# before the backswing, keeping the hanging edge outside its path.
		var guard := smoothstep(-.8,.21,swing)*maxf(drive,smoothstep(.07,.36,smooth.x))*(1.+1.85*maxf(sway,0.)) if side=="L" else 0.
		if side=="L":
			clearance = lerpf(clearance,guard,1.-exp(-dt*(44. if guard>clearance else 19.)))
			guard = clearance
		if actions:
			var arm_key := actions.angles("Arm"+side)
			rotate("Arm"+side,arm,arm_key.y,arm_key.z+.132*guard)
		else:
			rotate("Arm"+side,arm,-sign_x*.085*drive*(1.-swing),.132*guard+sign_x*(.052*drive+(.43-.18*lift)*air+.013*breath))
		var bend := actions.angles("Elbow"+side) if actions else Vector3.ZERO
		rotate("Elbow"+side,elbow,bend.y,bend.z)
		var release := pitch-smooth.x
		var wrist := actions.angles("Hand"+side) if actions else Vector3(.075*swing,.068*sign_x*drive,-sign_x*.055*run)
		rotate("Hand"+side,wrist.x+.038*push+.34*release,wrist.y-.24*sign_x*release,wrist.z)
		if jump_wrists and (airborne or landing>0.):
			var weight := smoothstep(0.,.72,1.-takeoff) if airborne else smoothstep(.12,.94,landing)
			jump_wrists.relax(side,weight)
		for finger in ["Index","Middle","Ring","Little"]:
			rotate(finger+".02."+side,0.,0.,-sign_x*(.16+.15*drive+.32*run))
		sleeves(side,sign_x,smooth.x+elbow,drag,guard,dt)
		var hem := follow("Hem"+side,Vector3(.031*swing+.065*push-.045*lift,0.,sign_x*(.025*drive+.041*air)-.082*sway),21.,.57,dt)
		rotate("Hem"+side,hem.x,0.,hem.z)
		leg(side,left if side=="L" else right,shift,floor_rot)
	# Both knees must be posed before solving either side.
	pleat_drive = move_toward(pleat_drive, maxf(amount,air), dt*(7. if amount>pleat_drive else 1.65))
	for side in ["L","R"]:
		if not detached: pleats(side,dt)

# Normalized swing after toe-off. Fore-aft travel, clearance (m),
# ankle pitch (rad). The trailing heel folds before the knee passes.
const RECOVERY := [
	Vector3(-.286,0,0),Vector3(-.52,.135,.53),
	Vector3(-.582,.298,.88),Vector3(-.508,.406,.98),
	Vector3(-.362,.366,.86),Vector3(-.178,.30,.61),
	Vector3(.014,.23,.32),Vector3(.21,.168,.075),
	Vector3(.38,.117,-.095),Vector3(.454,.055,-.128),
	Vector3(.286,0,0)]
func recovery(t: float) -> Vector3:
	var u := t*10.
	var i := mini(9,floori(u))
	return RECOVERY[i].cubic_interpolate(RECOVERY[i+1],RECOVERY[maxi(0,i-1)],RECOVERY[mini(10,i+2)],u-i)

# xyz is ankle position, w is pitch. At walk the two 53% supports overlap.
func step_target(side: String, cycle: float, stride: float, floor_rot: Quaternion, drop: float) -> Vector4:
	var side_sign := 1. if side=="L" else -1.
	# Ground speed changes immediately. Shorten stance before the upper
	# body finishes blending so the planted leg stays within reach.
	var stance := lerpf(.53,.176*3.25/(3.25+.55*sprint),minf(1.,run*2.55))
	var t := clampf((cycle-stance)/(1.-stance),0.,1.)
	var up := sin(PI*t)
	if actions and actions.external_weight>0.:
		# Match the vertical tangent of the planted ankle at both ends of swing.
		# The original sine starts at full slope as the support lock is released.
		var ease := smoothstep(0.,.16,t)*smoothstep(0.,.19,1.-t)
		up *= lerpf(1.,ease,actions.external_weight)
	up *= (1.+.12*run*(1.-up))*(1.-smoothstep(.977,1.,t))
	var z := stride*(stance*.5-cycle+smoothstep(.035,.965,t))
	var arc := Vector3.ZERO
	if run>0. and t>0.:
		arc = recovery(t)
		# Preserve the support velocity and pitch through the seams.
		var blend := run*smoothstep(0.,.085,t)*(1.-smoothstep(.89,.98,t))
		z = lerpf(z,arc.x,blend)
	var target: Vector3 = rest["Foot"+side]
	target.x = lerpf(target.x,side_sign*.105,amount)
	target.z = lerpf(target.z,z,amount*(1.-.42*pivot_load))
	if pivot_leg*side_sign<0. and handover>=1.:
		var opening := (smoothstep(.12,.75,t) if cycle>stance else 1.)*absf(bearing)*amount
		target.x += side_sign*opening*(.03 if spin else .09)
		target.z += opening*(.056 if spin else .091)
	# Heel -> flat -> toe. Roll about the boot's contact patch, not
	# the ankle centre. Use less roll at sprint cadence.
	var heel := .17*smoothstep(.59,.84,t)*(1.-smoothstep(.87,1.,t))
	var toe := .31*smoothstep(0.,.16,t)*(1.-smoothstep(.19,.61,t))
	var roll := (toe-heel)*amount*(1.-run)
	var pivot := Vector3(0.,-.098,.144 if roll>0 else -.047)
	target += pivot-Quaternion(Vector3.RIGHT,roll)*pivot
	var pass_low := smoothstep(.32,.64,t)*(1.-smoothstep(.74,.94,t))
	target.y += amount*up*lerpf(.097+.028*cos(t*PI)-.025*pass_low,.38,run)
	var pitch := roll+up*amount*(.14+.47*run)
	if run>0. and t>0.:
		var blend := run*smoothstep(0.,.04,t)*(1.-smoothstep(.91,.98,t))
		target.y = lerpf(target.y,rest["Foot"+side].y+arc.y*amount,blend)
		pitch = lerpf(pitch,arc.z*amount,blend)
	if actions and not airborne and not gathering and t>.0:
		# Carry the keyed leg through mid-swing. Fade to the world anchor
		# before loading the sole and keep heel/toe contact on the IK arc.
		var weight := lerpf(.35,.50,actions.external_weight)
		var blend := smoothstep(.18,.38,t)*(1.-smoothstep(.68,.87,t))*amount*weight
		var free := actions.ankle(side,rest)
		target.z = lerpf(target.z,free.z,blend)
		target.y = lerpf(target.y,maxf(free.y,rest["Foot"+side].y+.075),blend)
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
	# Let the trailing toe extend before folding the legs under the body.
	var fold := air*(1.-.76*smoothstep(.36,1.,takeoff))
	if actions and airborne:
		jump = jump.lerp(actions.ankle(side,rest), .65)
		# Borrow the donor's tucked legs after liftoff. The same ankle
		# targets hand back to the planted solver as the flight blend ends.
		fold = maxf(fold,.75*actions.air_weight)
	target = target.lerp(jump,fold)
	return Vector4(target.x,target.y,target.z,lerpf(pitch,.29+.13*lift,fold)+.15*takeoff)

func plant_foot(side: String, side_sign: float, target: Vector3, stance: bool, t: float) -> Vector3:
	# Recover the previous contact in this frame, including actual
	# translation and yaw. Release progressively as the leg lifts.
	var plant: Plant = plants[side]
	if not airborne and previous_speed>.02 and relative.origin.length_squared()<(.16 if sprint>.6 else .09):
		# Let the sole complete its roll across the stance boundary.
		if stance or (plant.held and t<.018 and run<.05 and pivot_load>.15):
			if plant.held:
				var last: Vector4 = last_steps[side]
				var fixed := relative*Vector3(last.x,last.y,last.z)
				var yaw := relative.basis.get_euler().y
				var toe_yaw := plant.twist+yaw
				plant.twist = clampf(toe_yaw,-1.18,1.18)
				# Use a shorter pivot radius for a spin once the ankle can no
				# longer turn with the floor.
				var pivot := Vector3(0.,0.,.012 if spin else .026)
				fixed += pivot.rotated(Vector3.UP,toe_yaw)-pivot.rotated(Vector3.UP,plant.twist)
				var wanted := fixed
				# Reserve lateral reach while the boot still carries yaw.
				# Unwinding the chest is not a new footfall.
				var turned := smoothstep(.08,.89,absf(plant.twist))
				var opening := maxf(pivot_load,turned*(1.-.64*run)*smoothstep(.0,.33,pivot_load))
				var inner := lerpf(.036,-.082-.033*run,opening)
				var outer := .27+(.155+.048*run)*opening
				fixed.x = side_sign*clampf(side_sign*fixed.x,inner,outer)
				var extent := .365+.065*opening+.019*run
				# A straight walking leg can trail farther. Reserve extension
				# for lateral reach, recent hip travel and the transition to a run.
				var trail := extent+maxf(0.,.446-extent-absf(balance.z))*(1.-smoothstep(.02,.11,absf(fixed.x-side_sign*.105)))
				trail = lerpf(trail,extent,smoothstep(0.,.22,run))
				fixed.z = clampf(fixed.z,-trail,extent)
				fixed.y = target.y
				plant.offset = target.lerp(fixed,smoothstep(0.,.23,handover))-target
				if absf(plant.twist)>.02 or pivot_load>0.:
					var miss := wanted-target-plant.offset
					miss.y = 0.
					miss *= smoothstep(0.,.33,handover)
					if miss.length_squared()>residual.length_squared():
						residual = miss
						loaded = side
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
	# Reserve a little flexion so the reachable ankle does not drive
	# the walking knee through the steep end of the IK extension curve.
	var reserve := .006*actions.external_weight if actions and not airborne else 0.
	var radius := joint.distance_to(rest["Thigh"+side])+joint.distance_to(rest["Foot"+side])-.002-reserve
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
	pose_space.set_bone_pose_rotation(ids[thigh],hip_rotation.inverse()*a)
	pose_space.set_bone_pose_rotation(ids[knee],a.inverse()*b)
	pose_space.set_bone_pose_rotation(ids[foot],b.inverse()*floor_rot*Quaternion(Vector3.UP,plants[side].twist)*Quaternion(Vector3.RIGHT,goal.w))

# Two world-space particles per free panel. Store offsets from moving
# pins (not bone angles) to avoid subtracting large world positions.
class DrapePanel:
	var pin := Vector3.ZERO
	var origin := Vector3.ZERO
	var mid := .19*Vector3.DOWN
	var tip := .24*Vector3.DOWN
	var mid_v := Vector3.ZERO
	var tip_v := Vector3.ZERO
	var ready := false

	func advance(seam: Vector3, frame: Transform3D, wind: Vector3, free: float, dt: float) -> void:
		var travel := frame.origin-origin
		var delta := seam-pin
		if not ready or dt>.1 or delta.length_squared()>.45:
			attached = false
			mid = .19*Vector3.DOWN
			tip = .24*Vector3.DOWN
			mid_v = Vector3.ZERO
			tip_v = Vector3.ZERO
			delta = Vector3.ZERO
			travel = Vector3.ZERO
			ready = true
		origin = frame.origin
		pin = seam
		if dt<=0. or dt>.1: return
		var steps := clampi(ceili(dt*120.),1,12)
		var h := dt/steps
		# Air entrainment carries most of the cloth along with the wearer.
		# Only the seam-relative component drives the wave at steady speed.
		var pull := (delta-travel).limit_length(4.*dt)*.35*free/steps
		var gravity := Vector3.DOWN*9.81+frame.basis*wind
		# Bending stiffness restores the rest drape when the wrist stops.
		var tension := 1.-free
		for i in steps:
			var prior := mid
			mid_v = (mid_v+(gravity-Vector3(mid.x,0.,mid.z)*tension*98.)*h)/(1.+(10.+9.*tension)*h)
			mid = (mid+mid_v*h-pull).normalized()*.19
			mid_v = mid_v.slide(mid.normalized())
			tip_v = (tip_v+(gravity-Vector3(tip.x,0.,tip.z)*tension*92.)*h)/(1.+(9.+8.*tension)*h)
			tip = (tip+tip_v*h-.72*(mid-prior+pull)).normalized()*.24
			tip_v = tip_v.slide(tip.normalized())

	# The rear edge is a second rail. Residuals are world vectors relative
	# to the skinned guide, so turning cannot rotate stored momentum.
	var rib := Vector3.ZERO
	var leaf := Vector3.ZERO
	var velocity := Vector3.ZERO
	var trailing := Vector3.ZERO
	var previous := Vector3.ZERO
	var attached := false

	func edge(anchor: Vector3, across: Vector3, up: Vector3, dt: float) -> void:
		var step := anchor-previous
		previous = anchor
		if not attached or dt<=0. or dt>.1 or step.length_squared()>.16:
			attached = true
			rib = Vector3.ZERO
			leaf = Vector3.ZERO
			velocity = Vector3.ZERO
			trailing = Vector3.ZERO
			return
		# Move the leading seam, constrain width and bind the
		# free corner to the middle with a shorter tether.
		var count := ceili(dt*120.)
		var h := dt/count
		var pull := step.limit_length(3.*dt)*.25/count
		var down := Vector3.DOWN*9.81
		# The pattern is already hanging at bind. Keep the lower edge
		# from stretching; sweeping the fold through air lifts it.
		var pressure := minf(absf(step.dot(across))/dt,2.5)
		var lift := up*(pressure*pressure*3.8)
		var normal := up.cross(across)
		var billow := normal*clampf(step.dot(across)/dt*4.,-9.,9.)
		for i in count:
			var old := rib
			velocity = (velocity+h*(down+lift+billow-rib*480.))/(1.+24.*h)
			rib += velocity*h-pull
			rib += ((across*.17+rib).limit_length(.18)-across*.17-rib)*.55
			rib = rib.limit_length(.057)
			trailing = (trailing+h*(down+lift*.72-leaf*315.+(rib-leaf)*160.))/(1.+20.*h)
			leaf += trailing*h-.54*pull+.32*(rib-old)
			leaf = rib+(leaf-rib).limit_length(.042)
			leaf = leaf.limit_length(.064)
			leaf.y = maxf(leaf.y,-.026)
			rib.y = maxf(rib.y,-.021)

const Sheet = preload("res://avatar/sheet.gd")
var sheets := [Sheet.new(),Sheet.new()]
var panels := [DrapePanel.new(),DrapePanel.new()]

func sleeves(side: String, sign_x: float, pitch: float, drag: float, guard: float, dt: float) -> void:
	var frame := rig.global_transform
	var panel: DrapePanel = panels[0 if side=="L" else 1]
	var seam := frame*pose_space.get_bone_global_pose(ids["Drape"+side]).origin
	panel.advance(seam,frame,Vector3(-sway*1.7,0.,-drag*6.),maxf(amount,air),dt)
	var local := frame.basis.inverse()
	var mid := local*panel.mid
	var tip := local*panel.tip
	var a := clampf(atan2(-mid.z,-mid.y),-.42,.54)
	var b := clampf(atan2(-tip.z,-tip.y),-.42,.54)
	var side_pull := clampf(mid.x*3.,-.09,.09)
	var fast := smoothstep(0.,1.,maxf(air,run))
	var upper := follow("Drape"+side,Vector3(pitch,drag,-.13*sign_x*air-.29*sway),27.,.77,dt)
	var lower := follow("Fold"+side,upper,21.,.73,dt)
	var edge := follow("Cuff"+side,lower,17.,.72,dt)
	# Keep the opening moving with the forearm. In a sprint the panel
	# streams back from the elbow rather than wrapping around the wrist.
	# Project the hand relative to the chest. The asymmetric authored
	# pose puts the right wrist farther back, even at full extension.
	var shoulder := pose_space.get_bone_global_pose(ids["Arm"+side]).origin
	var wrist := pose_space.get_bone_global_pose(ids["Hand"+side]).origin
	var reach := wrist.z-shoulder.z
	var forward := smoothstep(.015,.285,reach)
	var catch := lerpf(.37,1.,forward)*amount*(1.-fast)
	# Keep the front stroke untouched. Normalize the return to the
	# different reach of each shoulder, then use the spare spring axis.
	var sweep := 1.-smoothstep(-.045,.142,reach) if side=="L" else 1.-smoothstep(-.19,.034,reach)
	var recovery := sweep*amount*(1.-fast)*(1.-.75*pivot_load)
	var wave := follow("Sweep"+side,Vector3(catch,recovery,0.),42.,.74,dt)
	var trail := (.220 if side=="L" else .191)*wave.y
	var send := (.228 if side=="L" else .460)*wave.x
	var hang := lerpf(.15,.86,amount)*upper.x+.42*a-pitch
	var stream := 1.12*upper.y-.39*upper.x
	var root_angle := clampf(lerpf(hang,stream,fast)-send*.42+trail*.42,-.78,1.08)
	var bend := lerpf(.65*a-.20*upper.x+.09*(lower.x-pitch),.27*(lower.x-pitch)+.19*lower.y,fast)
	var curl := lerpf(.61*b-.55*a+.11*(edge.x-upper.x),.25*(edge.x-upper.x)+.14*edge.y,fast)
	var twist := clampf(a-b,-.24,.24)*sign_x
	# As the trailing panel drops, the elbow can already be closing.
	var shoulder_open := clampf(guard,0.,1.)*(1.-fast)
	var blade_guard := smoothstep(.0,.18,a)*(.14-.08*fast) if side=="L" else 0.
	# The free edge hangs in from the flared rest pose. Leave room
	# on the sword side, particularly during the return stroke.
	var hang_in := (.115 if side=="R" else -.138*shoulder_open)*(1.-fast)
	var spill := sign_x*.17*absf(lower.x-upper.x)
	if side=="L": spill += .18*trail
	# The right panel crosses the hip on a hard inward turn.
	if side=="R": spill -= .135*smoothstep(.12,.45,-sway)*pivot_load
	rotate("Drape"+side,root_angle,.18*twist,upper.z+.26*guard+side_pull*.55+blade_guard*(1.-shoulder_open)+spill+hang_in-.13*shoulder_open)
	rotate("Fold"+side,clampf(bend-send*.65+trail*.65,-.61,.57),-.35*twist,lower.z*.29+.063*guard+side_pull*.42-.46*spill)
	rotate("Cuff"+side,clampf(curl-send*.38+trail*.38,-.53,.48),.35*twist,edge.z*.48+.17*guard+.30*(lower.x-edge.x)*sign_x+clampf(tip.x*2.,-.1,.1))

	# Restore guide translations before sampling this frame.
	for key in ["Fold"+side,"Cuff"+side]:
		pose_space.set_bone_pose_position(ids[key],pose_space.get_bone_rest(ids[key]).origin)
	var fold := pose_space.get_bone_global_pose(ids["Fold"+side])
	var cuff := pose_space.get_bone_global_pose(ids["Cuff"+side])
	var elbow := pose_space.get_bone_global_pose(ids["Elbow"+side])
	var hip_pose := pose_space.get_bone_global_pose(ids.Pelvis)
	var start_world: Vector3 = frame*hip_pose*(Aoi.POINTS[5]-rest.Pelvis)
	var end_world: Vector3 = frame*hip_pose*(Aoi.POINTS[10]-rest.Pelvis)
	var sheet: Sheet = sheets[0 if side=="L" else 1]
	var guide := PackedVector3Array()
	var centre := frame*(elbow.origin.lerp(wrist,.55)+Vector3.DOWN*.045)
	var top := frame.basis*elbow.basis
	var middle := frame.basis*fold.basis
	var bottom := frame.basis*cuff.basis
	for p in sheet.pattern:
		var t := -p.y/.4
		var row := centre-middle.y*minf(.2,-p.y)-bottom.y*maxf(0.,-p.y-.2)
		var width := top.z.lerp(middle.z,minf(1.,2.*t)).lerp(bottom.z,maxf(0.,2.*t-1.))
		guide.append(row+p.z*width.normalized())
	sheet.solve(frame,guide,frame*elbow.origin,frame*wrist,frame*hip_pose.origin,start_world,end_world,side=="L",dt)
	# Transfer curvature, not root travel. The guide is already moving
	# with the wrist, so remove the centreline motion shared by each row.
	var middle_drift := sheet.points[12]-guide[12]
	var hem_drift := sheet.points[22]-guide[22]
	var rib := local*(sheet.points[10]-guide[10]-middle_drift*.78).limit_length(.05)
	var leaf := local*(sheet.points[20]-guide[20]-hem_drift*.78).limit_length(.06)
	var bow := local*(sheet.points[14]-guide[14]-middle_drift*.78).limit_length(.045)
	var point := local*(sheet.points[24]-guide[24]-hem_drift*.78).limit_length(.05)
	var across := frame.basis*fold.basis*Vector3.FORWARD
	panel.edge(frame.basis*(fold.origin-.08*fold.basis.z),across,frame.basis.y,dt)
	var mix := lerpf(.61,.22,forward)*(1.-.67*fast)*(1.-pivot_load)
	rib = (local*panel.rib).lerp(rib,mix)
	leaf = (local*panel.leaf).lerp(leaf,mix)
	bow *= mix
	point *= mix
	# The scabbard passes behind the left wrist. Limit the inward
	# excursion only on its side and ease out flutter while sprinting.
	var scale_edge := 1.-.68*fast
	if side=="L":
		var hip := pose_space.get_bone_global_pose(ids.Pelvis)
		var start: Vector3 = hip*(Aoi.POINTS[5]-rest.Pelvis)
		var end: Vector3 = hip*(Aoi.POINTS[10]-rest.Pelvis)
		var back: Vector3 = fold*(Vector3(.318,.80,-.052)-rest.FoldL)
		var corner: Vector3 = cuff*(Vector3(.326,.60,.035)-rest.CuffL)
		rib.x = maxf(rib.x,escape(back+rib,start,end))
		leaf.x = maxf(leaf.x,escape(corner+leaf,start,end))
	else:
		# Keep the fold outside the trunk while recovering from a right pivot.
		var clearance_x := .012*smoothstep(.08,.22,-sway)
		bow.x -= clearance_x
		rib.x = minf(.012,rib.x)-clearance_x
		leaf.x = minf(.018,leaf.x)
	var drape := pose_space.get_bone_global_pose(ids["Drape"+side])
	bow *= .36
	point *= .34
	# Let the hanging corner move under its own weight as the opening
	# lifts. Preserve forward reach while the trailing fold drops.
	var fall := local*Vector3.DOWN
	var drop := fall*(.013*wave.y+(.039 if side=="L" else .018)*wave.x)
	var flex := local*(hem_drift-middle_drift).limit_length(.13)
	var ripple := follow("Ripple"+side,flex,24.,.76,dt)
	var tail := Vector3(0.,ripple.y*.085,ripple.z*.047)*(1.-pivot_load)
	bow += drop*.3
	rib += drop*.55
	point += drop*.72+tail
	leaf += drop+tail
	pose_space.set_bone_pose_position(ids["Fold"+side],pose_space.get_bone_rest(ids["Fold"+side]).origin+drape.basis.transposed()*bow*scale_edge)
	pose_space.set_bone_pose_position(ids["Cuff"+side],pose_space.get_bone_rest(ids["Cuff"+side]).origin+fold.basis.transposed()*(point-bow)*scale_edge)
	pose_space.set_bone_pose_position(ids["Rib"+side],fold.basis.transposed()*(rib-bow)*scale_edge)
	pose_space.set_bone_pose_position(ids["Leaf"+side],cuff.basis.transposed()*(leaf-point)*scale_edge)

	# Pull the centre ridge separately from the two boundary rails.
	# A limb reversal changes both the sign of the lag and the side
	# under pressure. The distal fold responds later than the middle.
	var pressure := local*(sheet.points[12]-(sheet.points[10]+sheet.points[14])*.5)
	var load := clampf(pitch-upper.x,-.4,.4)
	var swell := sign_x*clampf(.012+pressure.x*sign_x*.47+absf(load)*.045,-.008,.033)
	var crease := follow("Tuck"+side,Vector3(swell,.009+load*.033,load*.066),30.,.68,dt)
	var tip_fold := follow("TuckEnd"+side,Vector3(-crease.x*.42,crease.z*.64,crease.z*.75),19.,.62,dt)
	var free := pleat_drive*(1.-.76*pivot_load)
	for rail in ["Fold","Rib","Cuff","Leaf"]:
		var key: String = rail+side
		var upper_ridge: bool = rail=="Fold" or rail=="Rib"
		var shape := crease if upper_ridge else tip_fold
		# A reversal compresses one edge and opens the other. Orient
		# the ridge as well as translating it so its shading can roll.
		var edge_sign := 1. if rail=="Fold" or rail=="Cuff" else -1.
		var pinch := clampf((crease.z-tip_fold.z)*14.,-.43,.43)
		var roll_fold := (pinch*edge_sign+.08)*free
		shape.y += edge_sign*pinch*.036
		shape.z += edge_sign*(.011+absf(pinch)*.021)
		if not upper_ridge: shape.z -= tip_fold.y*.28
		if side=="L" and shape.x<0.: shape.x *= .25
		var parent := pose_space.get_bone_global_pose(ids[key])
		var child: int = ids["Tuck"+key]
		var rotation := Quaternion.from_euler(Vector3(roll_fold*.28,sign_x*roll_fold*.51,-sign_x*roll_fold*.19))
		# Centre each twist on the cloth instead of its upper bind pivot.
		var pivot := Vector3(0.,-.082 if upper_ridge else -.058,0.)
		pose_space.set_bone_pose_rotation(child,rotation)
		pose_space.set_bone_pose_position(child,parent.basis.transposed()*shape*free+pivot-rotation*pivot)

	# Measure approach in the forearm frame. The bent right hand sits
	# in front of the hanging panel. Guide the ridge along the
	# inside of the hand. Compensate at the next joint so the free
		# end retains its swing with only a small tug from the cloth.
	if side=="R":
		var knuckle := Vector3(-.31,.8,-.064)
		var ridge_pose := pose_space.get_bone_global_pose(ids.FoldR)
		var palm_point: Vector3 = elbow.affine_inverse()*(ridge_pose*(knuckle-rest.FoldR))+rest.ElbowR
		var over := maxf(0.,palm_point.z-knuckle.z-.009)
		var engage := smoothstep(0.,.065,over)
		# In a right pivot the inside route closes. Slide behind the
		# fingers instead of letting the hanging edge enter the torso.
		var center: Vector3 = pose_space.get_bone_global_pose(ids.Spine).affine_inverse()*(ridge_pose*(knuckle-rest.FoldR))
		var blocked := maxf(smoothstep(-.294,-.248,center.x),smoothstep(0.,.12,-sway))
		var inside := Vector3(-.102,0.,minf(over*.3,.06))*engage
		var behind := Vector3(0.,0.,minf(over*1.22,.215))*smoothstep(0.,.02,over)
		var shift := elbow.basis*inside.lerp(behind,blocked)
		pose_space.set_bone_pose_position(ids.FoldR,pose_space.get_bone_pose_position(ids.FoldR)-drape.basis.transposed()*shift)
		pose_space.set_bone_pose_position(ids.CuffR,pose_space.get_bone_pose_position(ids.CuffR)+ridge_pose.basis.transposed()*(shift-elbow.basis.z*.012*engage))

		# The rear selvage crosses the flared hip before the wrist.
		# Slide only this edge around the skirt, leaving the palm clear.
		var selvage := pose_space.get_bone_global_pose(ids.RibR)
		var waist := hip_pose.affine_inverse()*selvage
		var compression := 0.
		for probe in [Vector3(-.18,.89,-.217),Vector3(-.209,.838,-.19),Vector3(-.23,.79,-.165)]:
			var p: Vector3 = waist*(probe-rest.RibR)+rest.Pelvis
			var depth := 1.-smoothstep(.064,.195,absf(p.z))
			compression = maxf(compression,(.244+p.x)*depth*smoothstep(.63,.74,p.y)*(1.-smoothstep(.935,1.035,p.y)))
		hip_pressure = smoothstep(.015,.078,compression)*pleat_drive
		var offset := hip_pose.basis.x*minf(compression*1.18,.108)*pleat_drive
		# Counter the rib's small shared influence on the finger-side seam.
		# Keep the cuff and hanging corner in their own frames.
		var trim := offset*.01
		pose_space.set_bone_pose_position(ids.FoldR,pose_space.get_bone_pose_position(ids.FoldR)+drape.basis.transposed()*trim)
		pose_space.set_bone_pose_position(ids.CuffR,pose_space.get_bone_pose_position(ids.CuffR)-ridge_pose.basis.transposed()*trim)
		pose_space.set_bone_pose_position(ids.RibR,pose_space.get_bone_pose_position(ids.RibR)-ridge_pose.basis.transposed()*(offset+trim))

func escape(point: Vector3, start: Vector3, end: Vector3) -> float:
	var gap := point.distance_to(Geometry3D.get_closest_point_to_segment(point,start,end))
	return .043*(1.-smoothstep(.032,.112,gap))

var hip_pressure := 0.
var detached := false
var pleat_drive := 0.
var rear_release := {}
var front_release := {}
var skirts := [Sheet.new("L"),Sheet.new("R")]

func pleats(side: String, dt: float) -> void:
	var left := side=="L"
	var other := "R" if left else "L"
	var sheet: Sheet = skirts[0 if left else 1]
	var frame := rig.global_transform
	var pelvis := frame*pose_space.get_bone_global_pose(ids.Pelvis)
	var thigh := frame*pose_space.get_bone_global_pose(ids["Thigh"+side])
	var knee := frame*pose_space.get_bone_global_pose(ids["Knee"+side])
	var foot := frame*pose_space.get_bone_global_pose(ids["Foot"+side])
	var guide := PackedVector3Array()
	for p in sheet.pattern:
		var top: Vector3 = pelvis*(p-rest.Pelvis)
		var lower: Vector3 = thigh*(p-rest["Thigh"+side])
		# The waist carries the skirt. Contact with a retreating leg
		# pushes the back out, a receding leg cannot pull it forward.
		var follow_leg := 1.-smoothstep(.756,1.006,p.y)
		if p.z<-.05: follow_leg = 0.
		elif p.z>.05: follow_leg *= smoothstep(-.01,.05,(lower-top).dot(pelvis.basis.z))
		guide.append(top.lerp(lower,follow_leg))
	var blade: Vector3 = pelvis*(Aoi.POINTS[5]-rest.Pelvis)
	var end: Vector3 = pelvis*(Aoi.POINTS[10]-rest.Pelvis)
	sheet.solve(frame,guide,thigh.origin,knee.origin,foot.origin,blade,end,left,dt,
		frame*pose_space.get_bone_global_pose(ids["Thigh"+other]).origin,
		frame*pose_space.get_bone_global_pose(ids["Knee"+other]).origin)
	# Project bottom-row swing and front/back shear onto the existing
	# graduated hem weights. Never move the waist or rotate the legs.
	var inv := thigh.basis.inverse()
	var drift := Vector3.ZERO
	for i in range(20,25):
		drift += (sheet.points[i]-guide[i])*.2
	drift = inv*drift
	var shear := inv*(sheet.points[20]-guide[20]-sheet.points[24]+guide[24])
	var outward := 1. if left else -1.
	var pitch := clampf(-drift.z*1.4,-.094,.094)
	var twist := clampf(shear.x*.53,-.048,.048)
	var flare := outward*clampf(.028+drift.x*outward*1.45,.0,.105)
	# A passing knee lifts the front of the panel. Track vertical
	# curvature independently of the leg's pitch, including landing.
	var centre := inv*(sheet.points[12]-guide[12])
	var rise := clampf(drift.y-centre.y*.7,-.035,.115)
	var arc := follow("Billow"+side,Vector3(pitch,clampf(rise*.32,-.008,.025),flare),24.,.72,dt)
	var id: int = ids["Hem"+side]
	# During a crossover the inner pleat is weighted to both legs.
	# Reduce the extra flare as the base pose takes up its clearance.
	var freedom := pleat_drive*(1.-smoothstep(.035,.22,absf(sway)))
	pose_space.set_bone_pose_position(id,pose_space.get_bone_rest(id).origin+Vector3.UP*arc.y*freedom*.44)
	pose_space.set_bone_pose_rotation(id,pose_space.get_bone_pose_rotation(id)*Quaternion.from_euler(Vector3(arc.x,twist,arc.z)*freedom*.47))

	# Project the residual shape of the five free columns separately.
	# The shared hem already carries their mean. A crest meeting the
	# rising knee can open before the following crease catches up.
	var hem := frame*pose_space.get_bone_global_pose(id)
	var axis := pelvis.basis.z
	var knee_local: Vector3 = pelvis.affine_inverse()*knee.origin+rest.Pelvis
	# Intersect the hanging back with the upper-leg capsule in pelvis
	# space. Release the rear columns as soon as the thigh moves away.
	var hip_local: Vector3 = pelvis.affine_inverse()*thigh.origin+rest.Pelvis
	var sample_point := Vector3(hip_local.x,.755,-.122)
	var thigh_axis := Geometry3D.get_closest_point_to_segment(sample_point,hip_local,knee_local)
	var moving := smoothstep(0.,.21,pleat_drive)
	var loose := smoothstep(.093,.131,thigh_axis.z-sample_point.z)*moving
	var front := Vector3(hip_local.x,.755,.127)
	var ahead := Geometry3D.get_closest_point_to_segment(front,hip_local,knee_local)
	front_release[side] = smoothstep(.090,.127,front.z-ahead.z)*moving
	# One-sided follow-through: keep a little outward momentum
	# when the leg pulls clear, but never trail an approaching leg.
	var contact := Vector3(maxf(0.,ahead.z-.005),0.,minf(0.,thigh_axis.z+.018))
	var coast := follow("Skirt"+side,contact,25.,.86,dt)-contact
	rear_release[side] = loose
	var stride := axis.dot(knee.origin-frame*pose_space.get_bone_global_pose(ids["Knee"+other]).origin)
	var open := clampf(stride*3.,-1.,1.)
	var closing := smoothstep(.08,.24,absf(sway))
	var gait := amount*(1.-maxf(air,run))
	for k in 5:
		var current := inv*(sheet.points[20+k]-guide[20+k])
		var above := inv*(sheet.points[15+k]-guide[15+k])
		var local_drift := current-drift
		var radial := Vector3(outward*sin(k*PI/4.),0.,cos(k*PI/4.))
		var strain := local_drift.dot(radial)
		var spread := clampf(.006+strain*.36,-.003,.023)
		var lift_edge := clampf(local_drift.y*.57+(current.y-above.y)*.23,-.021,.019)
		var key := "Fan"+str(k)+"Hem"+side
		# The back and side release successively as the knee passes.
		# Use opposing pleat pressure rather than a periodic flutter.
		var alternating := 1. if k%2==0 else -1.
		var release := follow("Crease"+key,Vector3(open*gait,0.,0.),26.-k*2.7,.68,dt).x
		var across := Vector3(radial.z*outward,0.,-radial.x*outward)
		var local_fold := (across*.013+Vector3.UP*.009)*release*alternating
		var bend := follow(key,radial*spread+Vector3.UP*lift_edge+local_fold,29.-k*2.,.7,dt)
		var tilt := clampf((above.y-current.y)*1.9,-.135,.135)*freedom
		var rotation := Quaternion(radial.cross(Vector3.UP).normalized(),tilt)
		var pivot := Vector3(0.,-.11,0.)+radial*.11
		pose_space.set_bone_pose_rotation(ids[key],rotation)
		# A fast turn can pull the centre seam through the other leg.
		# Preserve clearance in pelvis space. The back opens in the
		# opposite direction to the front as the legs cross.
		var relief := Vector3.ZERO
		if k<=1:
			var midline := Vector3(-.012,.73,.15)
			var edge: Vector3 = pelvis.affine_inverse()*(hem*(midline-rest["Hem"+side]))+rest.Pelvis
			var folded_in := clampf((midline.x-edge.x)*outward-.014,0.,.031)
			relief = pelvis.basis.x*(outward*folded_in*closing)
			# Ease the leading ridge over a raised thigh.
			relief += thigh.basis.z*.010*smoothstep(.26,.39,knee_local.z)*pleat_drive
		elif k==2 and not left:
			# The outermost right pleat yields slightly under the sleeve.
			relief = pelvis.basis.x*.018*hip_pressure
		elif k>=3:
			relief = (pelvis.basis.x*clampf(sway*.07,-.024,.024)-axis*.016)*closing
		pose_space.set_bone_pose_position(ids[key],hem.basis.inverse()*(thigh.basis*bend*freedom+relief)+pivot-rotation*pivot)

		if k!=2:
			# Remove inherited forward leg motion around the waist.
			var rear: Transform3D = pelvis.translated_local(rest["Hem"+side]-rest.Pelvis)
			var pin := hem.affine_inverse()*rear
			var local := Transform3D(Basis(rotation),pose_space.get_bone_pose_position(ids[key]))
			var hang := Transform3D.IDENTITY.interpolate_with(pin,loose if k>=3 else front_release[side])*local
			var after := clampf(coast.z,-.023,0.) if k>=3 else clampf(coast.x,0.,.023)
			hang.origin += hem.basis.inverse()*axis*after*freedom*(1.-run)*.42
			pose_space.set_bone_pose_rotation(ids[key],hang.basis.get_rotation_quaternion())
			pose_space.set_bone_pose_position(ids[key],hang.origin)
