extends Node3D

const Portrait = preload("res://avatar/portrait.gd")
const Outfit = preload("res://avatar/outfit.gd")
const Motion = preload("res://avatar/motion.gd")
var rig := Skeleton3D.new()
var binding: Skin
var detailed: Dictionary[MeshInstance3D,Mesh] = {}
var distant := false
var motion := Motion.new()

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
	part("Body",Outfit.body(rig))
	part("Face",Portrait.face(rig.find_bone("Head")))
	part("Hair",Portrait.hair(rig.find_bone("Head"),rig.find_bone("Ponytail")))
	part("Tunic",Outfit.tunic(rig))
	part("Mantle",Outfit.mantle(rig))
	part("Trousers",Outfit.trousers(rig))
	part("Boots",Outfit.boots(rig))
	var socket := BoneAttachment3D.new()
	socket.name = "HeadSocket"
	rig.add_child(socket)
	socket.bone_name = "Head"
	var hat := MeshInstance3D.new()
	hat.name = "Hat"
	hat.mesh = Portrait.hat(rig.get_bone_global_rest(socket.bone_idx).origin)
	socket.add_child(hat)
	detailed[hat] = hat.mesh
	motion.install(self,rig)

func part(id: String,mesh: ArrayMesh) -> void:
	var instance := MeshInstance3D.new()
	instance.name = id
	instance.mesh = mesh
	instance.skin = binding
	instance.skeleton = NodePath("../Rig")
	add_child(instance)
	detailed[instance] = mesh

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
