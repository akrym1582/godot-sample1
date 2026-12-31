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

func _init(pelvis: Vector3) -> void:
	rest_height = pelvis
	var source := SOURCE.instantiate()
	var player: AnimationPlayer = source.get_node("AnimationPlayer")
	for name in player.get_animation_list():
		var clip := player.get_animation(name)
		clips[name] = clip
		var index := {}
		for i in clip.get_track_count():
			var path := clip.track_get_path(i)
			match clip.track_get_type(i):
				Animation.TYPE_ROTATION_3D:
					index[String(path.get_subname(0))] = i
				Animation.TYPE_POSITION_3D:
					assert(path.get_subname(0) == &"Pelvis")
					index["offset"] = i
		tracks[name] = index
	source.free()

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

func sample(m, vertical: float) -> void:
	# Ground phases always use the same physical step distance as the IK.
	mix_clip("Resting", fposmod(m.clock / clips.Resting.length, 1.), 1.)
	var dash := smoothstep(.4, 1., m.run)
	var jog := smoothstep(0., .48, m.run)
	mix_clip("Walk", m.phase, m.amount)
	mix_clip("Run", m.phase, jog*m.amount)
	mix_clip("Dash", m.phase, dash*m.amount)
	var mirror: bool = m.lead < 0.
	if m.airborne:
		var elapsed := (7. - vertical) / 19.
		var weight := smoothstep(-.025, .085, elapsed)
		if elapsed < .1:
			mix_clip("Launch", elapsed/.1, weight, mirror)
		elif vertical > 0.:
			mix_clip("Rise", 1.-vertical/5.1, 1., mirror)
		else:
			mix_clip("Fall", -vertical/7., 1., mirror)
	elif m.landing > 0.:
		mix_clip("Land", 1.-m.landing, smoothstep(0., .66, m.landing), mirror)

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
