extends Node3D

const Hero = preload("res://avatar/hero.gd")
var featured := false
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
	var socket := BoneAttachment3D.new()
	socket.name = "HeadSocket"
	rig.add_child(socket)
	socket.bone_name = "Head"
	hat.name = "Hat"
	socket.add_child(hat)
	wear(catalog.defaults())
	motion.install(self,rig)

const catalog = preload("res://wardrobe/catalog.tres")
var hat := MeshInstance3D.new()
var look := {}

func wear(next: Dictionary) -> void:
	var head := rig.find_bone("Head")
	var skin := Color(next.Skin)
	var body_changed: bool = look.get("Skin")!=next.Skin
	if body_changed:
		part("Body",Hero.hands(rig) if featured else Outfit.body(rig,skin))
	if body_changed or look.get("Eyes")!=next.Eyes:
		part("Face",Portrait.face(head,skin,Color(next.Eyes)))
	if look.get("Hair")!=next.Hair or look.get("Hair dye")!=next["Hair dye"]:
		part("Hair",Hero.mane(rig) if featured and next.Hair=="Ponytail" else Portrait.hair(head,rig.find_bone("Ponytail"),next.Hair,Color(next["Hair dye"])))
	if look.get("Jacket")!=next.Jacket or look.get("Fabric")!=next.Fabric:
		part("Tunic",Hero.jacket(rig) if featured and next.Jacket=="Haori" else Outfit.tunic(rig,next.Jacket,Color(next.Fabric)))
		part("Mantle",Outfit.mantle(rig,next.Jacket,Color(next.Fabric)))
	if look.get("Bottom")!=next.Bottom:
		part("Trousers",Hero.hakama(rig) if featured and next.Bottom=="Hakama" else Outfit.trousers(rig,next.Bottom))
	if look.get("Shoes")!=next.Shoes:
		part("Boots",Hero.boots(rig) if featured and next.Shoes=="Laced" else Outfit.boots(rig,next.Shoes))
	if look.get("Pin")!=next.Pin:
		hat.visible = next.Pin!="None"
		if hat.visible:
			var origin := rig.get_bone_global_rest(head).origin
			assign_mesh(hat,Hero.comb(origin) if featured and next.Pin=="Camellia" else Portrait.hat(origin,next.Pin))
		else:
			detailed.erase(hat)
			hat.mesh = null
	look = next.duplicate()

func assign_mesh(instance: MeshInstance3D,mesh: Mesh) -> void:
	detailed[instance] = mesh
	instance.mesh = mesh.get_meta("distant") if distant else mesh

func part(id: String,mesh: ArrayMesh) -> void:
	if featured and id=="Hair":
		var silk := ShaderMaterial.new()
		silk.shader = preload("res://avatar/lock.gdshader")
		mesh.surface_set_material(0,silk)
	elif id in ["Face","Hair","Tunic","Mantle","Trousers"]:
		preload("res://avatar/weave.gd").apply(mesh,id if id in ["Hair","Face"] else "Fabric")
		if featured and id=="Face":
			var skin := ShaderMaterial.new()
			skin.shader = preload("res://avatar/skin.gdshader")
			skin.set_shader_parameter("pores",mesh.surface_get_material(0).albedo_texture)
			mesh.surface_set_material(0,skin)
	var instance := get_node_or_null(id) as MeshInstance3D
	if not instance:
		instance = MeshInstance3D.new()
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
