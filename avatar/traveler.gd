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

static func eyelid(t: float) -> float:
	var phase := fposmod(t,7.1)
	for onset: float in [1.74,5.83]:
		var dt := phase-onset
		if dt>=0. and dt<.22:
			return smoothstep(0.,.081,dt)*(1.-smoothstep(.101,.22,dt))
	return 0.

static func glance(t: float) -> Vector2:
	var p := fposmod(t,9.4)
	var a := smoothstep(.68,.81,p)-smoothstep(2.23,2.39,p)
	var b := smoothstep(3.51,3.61,p)-smoothstep(5.34,5.47,p)
	var c := smoothstep(6.35,6.53,p)-smoothstep(8.41,8.55,p)
	return Vector2(-.122*a+.094*b-.046*c,-.042*a+.024*b-.064*c)

func _process(delta: float) -> void:
	elapsed += delta
	if distant:
		return
	var axes := rig.get_bone_global_pose(rig.find_bone("Head")).basis
	skin.set_shader_parameter("up_axis",axes.y)
	skin.set_shader_parameter("forward_axis",axes.z)
	skin.set_shader_parameter("blink",eyelid(elapsed))
	skin.set_shader_parameter("gaze",glance(elapsed))
	skin.set_shader_parameter("expression",.37*sin(elapsed*1.6)+.29*sin(elapsed*2.24))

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
