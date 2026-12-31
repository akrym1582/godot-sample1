extends "res://tools/single_humanoid/single_traveler.gd"

var revision: String = ProjectSettings.get_setting("rig_preview/revision","")
var inspect_jaw := OS.has_feature("avd")
var display_jaw := 0.
var lod_crossings := 0

func load_body(near: bool) -> Node3D:
	var path := "res://preview_data/Traveler.scn" if near else "res://preview_data/TravelFar.scn"
	var packed := ResourceLoader.load(path) as PackedScene
	if packed == null:
		fail("Missing packaged body "+path)
		return null
	var body := packed.instantiate()
	var skeleton := body.get_node_or_null("Skeleton3D") as Skeleton3D
	if skeleton == null or skeleton.get_bone_count()!=91 or skeleton.find_bone("Jaw")<0 or revision.length()!=40:
		body.free()
		fail("Invalid packaged rig or missing build revision")
		return null
	return body

func fail(reason: String) -> void:
	# Fail closed even in builds with assertions disabled.
	push_error("IslandLife Rig Preview: "+reason)
	get_tree().quit(1)

func update_detail(distance: float) -> void:
	if rig == null:
		return
	var previous := close
	super.update_detail(distance)
	if previous!=close:
		lod_crossings += 1
		if inspect_jaw:
			print("IslandLife preview LOD near=",close," distance=",distance,
				" blink=",meshes[3].get_blend_shape_value(0)," jaw=",display_jaw)

func drive_body(dt: float, speed: float, vertical: float, grounded: bool, normal: Vector3, turn: float) -> void:
	# Exercise bind continuity under a small non-neutral facial pose in CI.
	# The handset build retains neutral Jaw unless an Action animates it.
	if inspect_jaw:
		active_joint = "Jaw"
		display_jaw = 5.+2.*sin(elapsed*3.)
		joint_angle = -deg_to_rad(display_jaw)
	super.drive_body(dt,speed,vertical,grounded,normal,turn)
