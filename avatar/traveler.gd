extends Node3D

const NEAR := preload("res://avatar/Traveler.glb")
const FAR := preload("res://avatar/TravelFar.glb")
const Motion := preload("res://avatar/motion.gd")
var rig: Skeleton3D
var motion: Motion
var close := false
var meshes: Array[MeshInstance3D] = []
var near_mesh: Array[Mesh] = []
var far_mesh: Array[Mesh] = []
var elapsed := 0.0

func _ready() -> void:
	var body := FAR.instantiate()
	var detailed := NEAR.instantiate()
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
	motion = Motion.new(rig)

func update_detail(distance: float) -> void:
	var next := distance < (3.65 if close else 3.35)
	if next==close:
		return
	var blink := meshes[3].get_blend_shape_value(0)
	close = next
	for i in 4:
		meshes[i].mesh = near_mesh[i] if close else far_mesh[i]
	meshes[3].set_blend_shape_value(0,blink)

func animate(dt: float, speed: float, vertical: float, grounded: bool, normal: Vector3, turn: float) -> void:
	elapsed += dt
	var t := fmod(elapsed,7.6)
	var blink := minf(absf(t-1.8),absf(t-5.12))
	meshes[3].set_blend_shape_value(0,1.-smoothstep(.014,.102,blink))
	motion.update(dt,speed,vertical,grounded,normal,turn)
