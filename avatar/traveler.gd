extends Node3D
const Aoi = preload("res://avatar/aoi.gd")

const NEAR := preload("res://avatar/Traveler.glb")
const FAR := preload("res://avatar/TravelFar.glb")
const Motion := preload("res://avatar/motion.gd")
var rig: Skeleton3D
var motion: Motion
var close := false
var meshes: Array[MeshInstance3D] = []
var near_mesh: Array[Mesh] = []
var far_mesh: Array[Mesh] = []
const Profiles = preload("res://avatar/cloth/profile.gd")
var cloth_profile: Profiles
var hanging_sleeve := false
var free_sleeve := false
var native_bag := false
const Tube = preload("res://avatar/tube.gd")
var tube: Tube
const Kosode = preload("res://avatar/kosode.gd")
var coat: Kosode
var elapsed := 0.0

func panel_status() -> Array:
	if not coat or not coat.continuous or coat.continuous.panels.size()!=2:
		return []
	var p: Array = coat.continuous.panels
	return [p[0].backend(),p[0].solved_steps(),p[1].backend(),p[1].solved_steps(),Engine.physics_ticks_per_second]

func load_body(near: bool) -> Node3D:
	return (NEAR if near else FAR).instantiate()

func make_motion() -> Motion:
	return Motion.new(rig)

func fit_mount() -> void:
	Aoi.fit(rig)

func drive_body(dt: float, speed: float, vertical: float, grounded: bool, normal: Vector3, turn: float) -> void:
	motion.update(dt,speed,vertical,grounded,normal,turn)

func body_pair_error(_far: Node3D, _near: Node3D) -> String:
	return ""

func _ready() -> void:
	if not cloth_profile:
		cloth_profile = Profiles.standard()
	if not cloth_profile:
		get_tree().quit(1)
		return
	var body := load_body(false)
	var detailed := load_body(true)
	if body==null or detailed==null:
		if body: body.free()
		if detailed: detailed.free()
		return
	var mismatch := body_pair_error(body,detailed)
	if not mismatch.is_empty():
		push_error(mismatch)
		body.free()
		detailed.free()
		get_tree().quit(1)
		return
	add_child(body)
	rig = body.get_node("Skeleton3D")
	for part in ["Silk","Locks","Skin","Blink"]:
		var mesh := rig.get_node(part) as MeshInstance3D
		meshes.append(mesh)
		far_mesh.append(mesh.mesh)
		near_mesh.append(detailed.get_node("Skeleton3D/"+part).mesh)
		mesh.extra_cull_margin = 1.1
		if part=="Blink":
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	detailed.free()
	motion = make_motion()
	fit_mount()
	var full := full_cloth()
	if full or "--kosode" in OS.get_cmdline_user_args():
		coat=Kosode.new()
		coat.hanging_sleeve=hanging_sleeve
		coat.free_sleeve=free_sleeve
		coat.native_bag=native_bag
		add_child(coat)
		coat.init(full,meshes[0].skin.get_bind_count(),cloth_profile)
	if not coat and "--tube" not in OS.get_cmdline_user_args():
		return
	tube = Tube.new()
	tube.extra_airflow = "--calm-cloth" not in OS.get_cmdline_user_args()
	motion.detached = true
	add_child(tube)
	tube.init(cloth_profile)
	for i in 2:
		meshes[0].mesh=far_mesh[0] if i==0 else near_mesh[0]
		var split := tube.split(meshes[0])
		if coat:
			meshes[0].mesh=split
			split=coat.split(meshes[0])
		if i==0: far_mesh[0]=split
		else: near_mesh[0]=split
	meshes[0].mesh=far_mesh[0]
	tube.mesh.mesh=tube.skins[0]
	if coat: coat.mesh.mesh=coat.skins[0]

func full_cloth() -> bool:
	return OS.has_feature("android") or OS.has_feature("avd") or "--wafuku" in OS.get_cmdline_user_args()

func update_detail(distance: float) -> void:
	var next := distance < (3.65 if close else 3.35)
	if next==close:
		return
	var blink := meshes[3].get_blend_shape_value(0)
	close = next
	if tube: tube.mesh.mesh=tube.skins[int(close)]
	if coat: coat.mesh.mesh=coat.skins[int(close)]
	for i in 4:
		meshes[i].mesh = near_mesh[i] if close else far_mesh[i]
	meshes[3].set_blend_shape_value(0,blink)

func animate(dt: float, speed: float, vertical: float, grounded: bool, normal: Vector3, turn: float) -> void:
	blink(dt)
	drive_body(dt,speed,vertical,grounded,normal,turn)
	if tube: tube.step(motion,dt,-vertical if coat and coat.garment and not grounded else 0.)
	if coat: coat.step(motion,tube,meshes[0].skin,dt)

func blink(dt: float) -> void:
	elapsed += dt
	var t := fmod(elapsed,7.6)
	var lid := minf(absf(t-1.8),absf(t-5.12))
	meshes[3].set_blend_shape_value(0,1.-smoothstep(.014,.102,lid))
