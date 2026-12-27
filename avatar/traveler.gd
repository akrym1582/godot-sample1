extends Node3D

const Hero = preload("res://avatar/hero.gd")
const Portrait = preload("res://avatar/portrait.gd")
const Outfit = preload("res://avatar/outfit.gd")
const Motion = preload("res://avatar/motion.gd")
var rig := Skeleton3D.new()
var binding: Skin
var detailed: Dictionary[MeshInstance3D,Mesh] = {}
var distant := false
var motion := Motion.new()
var skin := ShaderMaterial.new()
var elapsed := 0.

var face: MeshInstance3D

# Small variations in the inter-blink interval and recovery duration.
static func eyelid(t: float) -> float:
	var phase := fposmod(t,27.43)
	for onset: float in [1.74,5.83,6.19,10.74,13.66,19.15,22.69,26.05]:
		var dt := phase-onset
		if dt>=0. and dt<.245:
			var end := .218+.022*sin(onset*2.7)
			return smoothstep(0.,.077,dt)*(1.-smoothstep(.099,end,dt))
	return 0.

static func glance(t: float) -> Vector2:
	var p := fposmod(t,25.7)
	const times := [0.,.76,2.19,3.54,5.46,6.28,8.37,10.09,12.42,13.58,16.84,19.23,21.94,23.89]
	const targets := [Vector2.ZERO,Vector2(-.11,-.04),Vector2(-.016,.012),Vector2(.099,.021),
		Vector2(.052,-.062),Vector2(-.044,-.053),Vector2.ZERO,Vector2(.053,.035),
		Vector2(.021,.009),Vector2(-.088,-.038),Vector2(.013,-.02),Vector2(.078,.017),
		Vector2(-.02,.014),Vector2.ZERO]
	for i in range(times.size()-1,0,-1):
		if p>=times[i]:
			var span := .144+.023*sin(times[i])
			return targets[i-1].lerp(targets[i],smoothstep(times[i],times[i]+span,p))
	return Vector2.ZERO

func _process(delta: float) -> void:
	elapsed += delta
	if distant:
		return
	var axes := rig.get_bone_global_pose(rig.find_bone("Head")).basis
	var closure := eyelid(elapsed)
	var mood := .49*sin(elapsed*1.19)+.27*sin(elapsed*.62)+.16*sin(elapsed*2.15)
	face.set_blend_shape_value(0,closure)
	face.set_blend_shape_value(1,maxf(0.,mood)*(1.-closure))
	skin.set_shader_parameter("up_axis",axes.y)
	skin.set_shader_parameter("blink",closure)
	skin.set_shader_parameter("gaze",glance(elapsed))
	skin.set_shader_parameter("expression",mood)

func bone(id: String,parent: String,origin: Vector3) -> void:
	var index := rig.add_bone(id)
	if not parent.is_empty():
		var ancestor := rig.find_bone(parent)
		rig.set_bone_parent(index,ancestor)
		origin -= rig.get_bone_global_rest(ancestor).origin
	rig.set_bone_rest(index,Transform3D(Basis.IDENTITY,origin))

func _ready() -> void:
	rig.name = "Rig"
	add_child(rig)
	bone("Pelvis","",Vector3(0,.96,0))
	bone("Spine","Pelvis",Vector3(0,1.112,0))
	bone("Head","Spine",Vector3(0,1.545,0))
	for side in [-1,1]:
		var suffix := "L" if side>0 else "R"
		bone("Thigh"+suffix,"Pelvis",Vector3(side*.1,.96,0))
		bone("Knee"+suffix,"Thigh"+suffix,Vector3(side*.1,.53,0))
		bone("Foot"+suffix,"Knee"+suffix,Vector3(side*.1,.1,0))
		bone("Arm"+suffix,"Spine",Vector3(side*.208,1.375,0))
		bone("Elbow"+suffix,"Arm"+suffix,Vector3(side*.264,1.107,-.015))
		bone("Hand"+suffix,"Elbow"+suffix,Vector3(side*.282,.826,.018))
	bone("Cape","Spine",Vector3(0,1.398,-.109))
	bone("Ponytail","Head",Vector3(0,1.747,-.101))
	rig.reset_bone_poses()
	binding = rig.create_skin_from_rest_transforms()
	var socket := BoneAttachment3D.new()
	socket.name = "HeadSocket"
	rig.add_child(socket)
	socket.bone_name = "Head"
	hat.name = "Hat"
	socket.add_child(hat)
	var head := rig.find_bone("Head")
	part("Body",Hero.hands(rig))
	part("Face",Portrait.face(head))
	face = get_node("Face")
	part("Hair",Hero.mane(rig))
	part("Tunic",Hero.jacket(rig))
	part("Mantle",Outfit.mantle(rig))
	part("Trousers",Hero.hakama(rig))
	part("Boots",Hero.boots(rig))
	assign_mesh(hat,Hero.comb(rig.get_bone_global_rest(head).origin))
	motion.install(self,rig)

var hat := MeshInstance3D.new()

func assign_mesh(instance: MeshInstance3D,mesh: Mesh) -> void:
	detailed[instance] = mesh
	instance.mesh = mesh.get_meta("distant") if distant else mesh

func part(id: String,mesh: ArrayMesh) -> void:
	if id=="Hair":
		var silk := ShaderMaterial.new()
		silk.shader = preload("res://avatar/lock.gdshader")
		silk.set_shader_parameter("fiber",preload("res://avatar/fiber.png"))
		mesh.surface_set_material(0,silk)
		preload("res://avatar/wisps.gd").new().attach(mesh,rig.find_bone("Head"))
	elif id=="Face":
		# The distant head uses the vertex palette shared with the GLB.
		# No facial texture reads or animated shader uniforms at that LOD.
		skin.shader = preload("res://avatar/skin.gdshader")
		skin.set_shader_parameter("complexion",preload("res://avatar/complexion.png"))
		skin.set_shader_parameter("relief",preload("res://avatar/relief.png"))
		mesh.surface_set_material(0,skin)
	elif id in ["Tunic","Mantle","Trousers"]:
		preload("res://avatar/weave.gd").apply(mesh,"Fabric")
	var instance := MeshInstance3D.new()
	instance.name = id
	instance.skin = binding
	instance.skeleton = NodePath("../Rig")
	add_child(instance)
	assign_mesh(instance,mesh)

func update_detail(distance: float) -> void:
	# Hysteresis keeps the detail stable as the arm encounters obstacles.
	if distance > 4.3 and not distant:
		distant = true
	elif distance < 3.9 and distant:
		distant = false
	else:
		return
	for instance in detailed:
		var mesh := detailed[instance]
		instance.mesh = mesh.get_meta("distant") if distant else mesh
