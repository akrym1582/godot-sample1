extends RefCounted

const STATES := ["Idle","Walk","Run","Jump"]
const PERIOD := [3.2,0.62,0.49,0.74]
const LEG := 0.43
var tree := AnimationTree.new()
var playback: AnimationNodeStateMachinePlayback
var state := "Idle"
var rig: Skeleton3D

func install(host: Node3D,skeleton: Skeleton3D) -> void:
	rig = skeleton
	var library := AnimationLibrary.new()
	var machine := AnimationNodeStateMachine.new()
	for i in STATES.size():
		var clip := AnimationNodeAnimation.new()
		clip.animation = STATES[i]
		library.add_animation(STATES[i],make_clip(i))
		machine.add_node(STATES[i],clip,Vector2(200+i*160,150))
	for source: String in STATES:
		for target: String in STATES:
			if source == target:
				continue
			var edge := AnimationNodeStateMachineTransition.new()
			edge.xfade_time = .085 if "Jump" in [source,target] else .135
			machine.add_transition(source,target,edge)
	var player := AnimationPlayer.new()
	player.name = "Clips"
	host.add_child(player)
	player.add_animation_library("",library)
	tree.name = "Locomotion"
	host.add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = machine
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	playback = tree.get("parameters/playback")
	playback.start("Idle")
	tree.advance(0)

func make_clip(id: int) -> Animation:
	var clip := Animation.new()
	clip.length = PERIOD[id]
	if id != 3:
		clip.loop_mode = Animation.LOOP_LINEAR
	for i in rig.get_bone_count():
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,NodePath("Rig:"+rig.get_bone_name(i)))
	var root := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(root,NodePath("Rig:Pelvis"))
	for i in 97:
		var t := i/96.0
		var time := t*clip.length
		var pose := sample_pose(id,t)
		for j in rig.get_bone_count():
			var angles: Vector3 = pose.get(rig.get_bone_name(j),Vector3.ZERO)
			clip.rotation_track_insert_key(j,time,Quaternion.from_euler(angles))
		clip.position_track_insert_key(root,time,pose.origin)
	return clip

# Solve the two equal leg segments from an ankle target in the sagittal plane.
static func leg_angles(forward: float,down: float) -> Vector2:
	var bend := acos(clampf(Vector2(forward,down).length()/(2*LEG),0.0,1.0))
	return Vector2(-atan2(forward,down)-bend,2*bend)

func sample_pose(id: int,t: float) -> Dictionary:
	var idle := id == 0
	var sprint := id == 2
	var jump := id == 3
	var wave := sin(TAU*t)
	var height := .951+.003*wave
	var lean := .015
	var twist := .014*wave
	var tuck := sin(PI*t)
	if jump:
		height = .872+.069*tuck
		lean = .15
	elif not idle:
		height = (.894 if sprint else .91)-(.046 if sprint else .025)*cos(2*TAU*t)
		lean = .24 if sprint else .08
		twist = (.19 if sprint else .115)*cos(TAU*t)
	var pose := {
		"origin":Vector3(.015*wave if not jump else 0,height,0),
		"Spine":Vector3(-lean,twist,0),
		"Head":Vector3(lean*.84,-twist*.85,0),
		"Ponytail":Vector3(.06+.045*wave+(.37 if sprint else .29*tuck if jump else .15 if not idle else 0.),-.11*wave,.077*wave),
		"Cape":Vector3(lean+.085+.045*wave+(.28 if sprint else .21*tuck if jump else 0.),-twist*.55,wave*.047)
	}
	if idle:
		pose.Head += Vector3(.021*wave+.01*sin(2.*TAU*t),.089*sin(TAU*t-.36),.019*cos(TAU*t))
		pose.Spine += Vector3(.007*cos(TAU*t),.017*wave,.012*wave)
	for side: int in [-1,1]:
		var suffix := "L" if side>0 else "R"
		var phase := fposmod(t+(.5 if side<0 else 0),1.0)
		var z := .025*side
		var lift := 0.0
		var toe := 0.0
		var swing := .04*wave*side
		var elbow := -.21+.031*wave*side
		if jump:
			z = side*.245*tuck
			lift = (.32 if side>0 else .22)*tuck
			toe = .44*tuck
			swing = side*.69*tuck
			elbow = -.36-.52*tuck
		elif not idle:
			# Travel backwards at world speed in stance and recover clear of the ground.
			var span := .77 if sprint else .65
			var contact: float = span/(PERIOD[id]*(8.0 if sprint else 4.0))
			if phase<contact:
				z = span*(.5-phase/contact)
			else:
				var u := (phase-contact)/(1.0-contact)
				# Continue the planted foot velocity into lift-off and back
				# through landing, tapering the correction during recovery.
				var exit := span*(1.-contact)/contact
				z = -.5*span*cos(PI*u)+exit*((1.-u)*pow(u,12.)-u*pow(1.-u,12.))
				lift = (.37 if sprint else .14)*sin(PI*u)*(1.2-.6*u)
				toe = (.92 if sprint else .49)*sin(PI*u)*(1.6-1.4*u)
			swing = (.88 if sprint else .47)*cos(TAU*(phase+.13))
			elbow = (-1.13 if sprint else -.33)+.16*swing
		var leg := leg_angles(z,height-.105-lift)
		pose["Thigh"+suffix] = Vector3(leg.x,0,0)
		pose["Knee"+suffix] = Vector3(leg.y,0,0)
		pose["Foot"+suffix] = Vector3(toe-leg.x-leg.y,0,0)
		pose["Arm"+suffix] = Vector3(swing-elbow*.49+lean,0,side*(.045 if not jump else .22))
		pose["Elbow"+suffix] = Vector3(elbow,0,0)
		pose["Hand"+suffix] = Vector3(-.052+.067*swing,side*(.41 if sprint else .19),side*.052)
	return pose

func update(delta: float,speed: float,dash: bool,grounded: bool,normal: Vector3) -> void:
	var next := "Idle"
	if not grounded:
		next = "Jump"
	elif speed>.18:
		next = "Run" if dash else "Walk"
	if state != next:
		state = next
		playback.travel(state)
	var rate := 1.0
	if state in ["Walk","Run"]:
		rate = clampf(speed/(8.0 if dash else 4.0),.48,1.12)
	tree.advance(delta*rate)
	if grounded:
		conform_to_floor(normal)

func conform_to_floor(normal: Vector3) -> void:
	# Fit ankles to the contact plane without changing the physics capsule.
	var slope := clampf(atan2(normal.z,normal.y),-.53,.53)
	for suffix in ["L","R"]:
		var hip := rig.find_bone("Thigh"+suffix)
		var knee := rig.find_bone("Knee"+suffix)
		var foot := rig.find_bone("Foot"+suffix)
		var a := flexion(hip)
		var b := a+flexion(knee)
		var z := -LEG*(sin(a)+sin(b))
		var down := LEG*(cos(a)+cos(b))
		var ankle := rig.get_bone_pose_position(0).y-down
		var influence := 1.0-smoothstep(.12,.29,ankle)
		var x := rig.get_bone_rest(hip).origin.x
		var rise := clampf(-(normal.x*x+normal.z*z)/maxf(.5,normal.y),-.14,.14)
		var pitch := flexion(foot)+b+slope*influence
		# During cross-fades a tilted toe can be below a correctly placed ankle.
		var relative := pitch-slope
		var toe_rise := maxf(.19*sin(relative),-.095*sin(relative))
		var clearance := .098*cos(relative)+toe_rise+.004
		var desired := maxf(ankle+rise*influence,rise+clearance)
		var fitted := leg_angles(z,rig.get_bone_pose_position(0).y-desired)
		rig.set_bone_pose_rotation(hip,Quaternion(Vector3.RIGHT,fitted.x))
		rig.set_bone_pose_rotation(knee,Quaternion(Vector3.RIGHT,fitted.y))
		rig.set_bone_pose_rotation(foot,Quaternion(Vector3.RIGHT,pitch-fitted.x-fitted.y))

func flexion(index: int) -> float:
	# Hinges can bend past 90 degrees, where Euler decomposition changes branches.
	var q := rig.get_bone_pose_rotation(index)
	return 2.0*atan2(q.x,q.w)
