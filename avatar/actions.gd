extends RefCounted
# Sample Blender's in-place actions on the physics clock. The GLB only
# provides tracks, never a second character or an independently ticking player.
const SOURCE = preload("res://avatar/Actions.glb")
var clips := {}
var tracks := {}
var rotations := {}
var offset := Vector3.ZERO
var active := ""
var rest_height: Vector3
var previous_vertical := 0.
var in_air := false
var impulse_from := {}
var impulse_offset := Vector3.ZERO
var external_weight := 0.
var air_weight := 0.

func _init(pelvis: Vector3) -> void:
	rest_height = pelvis
	var source := SOURCE.instantiate()
	var player: AnimationPlayer = source.get_node("AnimationPlayer")
	for name in player.get_animation_list():
		var clip := player.get_animation(name)
		add_clip(name,clip)
	source.free()

func add_clip(name: StringName, clip: Animation) -> void:
	clips[name] = clip
	var index := {}
	for i in clip.get_track_count():
		var path := clip.track_get_path(i)
		match clip.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				index[String(path.get_subname(0))] = i
			Animation.TYPE_POSITION_3D:
				assert(path.get_subname(0)==&"Pelvis")
				index["offset"] = i
	tracks[name] = index

func mix_clip(name: String, fraction: float, weight: float, mirror := false) -> void:
	if weight <= 0.:
		return
	active = name
	var clip: Animation = clips[name]
	var index: Dictionary = tracks[name]
	var time := clampf(fraction, 0., 1.) * clip.length
	var position := clip.position_track_interpolate(index.offset, time) - rest_height
	if mirror:
		position.x = -position.x
	offset = offset.lerp(position, weight)
	for bone: String in index:
		if bone == "offset":
			continue
		var q := clip.rotation_track_interpolate(index[bone], time)
		var target := bone
		if mirror:
			q = Quaternion(q.x, -q.y, -q.z, q.w)
			if bone.ends_with("L") or bone.ends_with("R"):
				target = bone.left(-1) + ("R" if bone.ends_with("L") else "L")
		if weight >= 1.:
			rotations[target] = q
		else:
			var previous: Quaternion = rotations[target]
			rotations[target] = previous.slerp(q, weight)

func sample(m, vertical: float, dt: float) -> void:
	# An extra jump can start from any point in flight. Preserve the
	# previous sample and blend into Rise without a second ground crouch.
	air_weight = 0.
	if not m.airborne:
		impulse_from.clear()
	elif in_air and vertical>6.5 and vertical>previous_vertical:
		impulse_from = rotations.duplicate()
		impulse_offset = offset
	in_air = m.airborne
	previous_vertical = vertical
	var mirror: bool = m.lead < 0.
	var wanted := 0.
	if clips.has(&"Female1Walk") and not m.airborne and m.landing<=0.:
		wanted = smoothstep(.06,.65,m.amount)*(1.-smoothstep(.07,.45,m.run))
		wanted *= 1.-.55*smoothstep(.25,.85,m.pivot_load)
	external_weight = move_toward(external_weight,wanted,dt*7.)
	if not impulse_from.is_empty():
		rotations.assign(impulse_from)
		offset = impulse_offset
		var carry := smoothstep(0., .15, (7.-vertical)/19.)
		mix_clip("Rise",1.-vertical/7.,carry,mirror)
		mix_flight(vertical,mirror)
		if vertical<=0.:
			impulse_from.clear()
		return
	# Ground phases always use the same physical step distance as the IK.
	mix_clip("Resting", fposmod(m.clock / clips.Resting.length, 1.), 1.)
	var dash := smoothstep(.4, 1., m.run)
	var jog := smoothstep(0., .48, m.run)
	mix_clip("Walk", m.phase, m.amount)
	if external_weight>0. and not m.airborne and m.landing<=0.:
		mix_clip("Female1Walk",m.phase,external_weight*m.amount)
	mix_clip("Run", m.phase, jog*m.amount)
	mix_clip("Dash", m.phase, dash*m.amount)
	if m.airborne:
		var elapsed := (7. - vertical) / 19.
		var weight := smoothstep(-.025, .085, elapsed)
		if elapsed < .1:
			mix_clip("Launch", elapsed/.1, weight, mirror)
		elif vertical > 0.:
			mix_clip("Rise", 1.-vertical/5.1, 1., mirror)
		else:
			mix_clip("Fall", -vertical/7., 1., mirror)
		mix_flight(vertical,mirror)
	elif m.landing > 0.:
		var recovery: float = 1.-m.landing
		mix_clip("Land",recovery,smoothstep(0.,.66,m.landing),mirror)
		if clips.has(&"Female1Touchdown"):
			var weight := .43*smoothstep(0.,.21,recovery)*(1.-smoothstep(.53,.88,recovery))
			mix_clip("Female1Touchdown",recovery,weight,mirror)

func mix_flight(vertical: float, mirror: bool) -> void:
	if not clips.has(&"Female1Flight"):
		return
	# Keyed poses follow the gameplay impulse. Restart the blend from
	# the saved pose at the second impulse instead of replaying a crouch.
	var flight := clampf((7.-vertical)/14.,0.,1.)
	air_weight = .64*smoothstep(.02,.24,flight)*(1.-smoothstep(.82,1.,flight))
	mix_clip("Female1Flight",flight,air_weight,mirror)

func angles(bone: String) -> Vector3:
	var q: Quaternion = rotations[bone]
	return q.get_euler()

func ankle(side: String, rest: Dictionary) -> Vector3:
	var thigh := "Thigh"+side
	var knee := "Knee"+side
	var foot := "Foot"+side
	var upper: Quaternion = rotations.Pelvis * rotations[thigh]
	var lower: Quaternion = upper * rotations[knee]
	return offset + rest.Pelvis + rotations.Pelvis * (rest[thigh]-rest.Pelvis) + upper * (rest[knee]-rest[thigh]) + lower * (rest[foot]-rest[knee])
