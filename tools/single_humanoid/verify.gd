extends SceneTree
const Candidate := preload("res://tools/single_humanoid/single_traveler.gd")
const Traveler := preload("res://avatar/traveler.gd")
const Bridge := preload("res://tools/humanoid_study/rig_bridge.gd")
const ADDED := ["Chest","UpperChest","Neck","LeftShoulder","RightShoulder","LeftToes","RightToes","LeftEye","RightEye","Jaw"]
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func geometry_equal(original: Mesh, candidate: Mesh) -> bool:
	var a := original.surface_get_arrays(0)
	var b := candidate.surface_get_arrays(0)
	return a[Mesh.ARRAY_VERTEX]==b[Mesh.ARRAY_VERTEX] and a[Mesh.ARRAY_INDEX]==b[Mesh.ARRAY_INDEX] 		and a[Mesh.ARRAY_NORMAL]==b[Mesh.ARRAY_NORMAL] and a[Mesh.ARRAY_COLOR]==b[Mesh.ARRAY_COLOR] 		and original.surface_get_blend_shape_arrays(0)==candidate.surface_get_blend_shape_arrays(0)

func skin_locality(original: Mesh, candidate: Mesh, far: bool) -> void:
	# Only the old flat inner-mouth strips are replaced. All outer vertices
	# retain their original shading and coordinates, including lower lip and jaw.
	var before := original.surface_get_arrays(0)
	var after := candidate.surface_get_arrays(0)
	var first := 2696 if far else 21249
	var end := 2808 if far else 21867
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
		var outer = before[channel].slice(0,first)
		outer.append_array(before[channel].slice(end))
		check(outer==after[channel].slice(0,outer.size()),"Skin outer surface or shading changed")
	var vertices: PackedVector3Array = after[Mesh.ARRAY_VERTEX]
	var original_count: int = before[Mesh.ARRAY_VERTEX].size()
	var retained := original_count-(end-first)
	for i in range(retained,vertices.size()):
		var p := vertices[i]-Vector3(.010897,1.550324,.090909)
		check(p.length()<.035,"Added vertex outside the mouth")
	print("SKIN old=",original_count," retained=",retained," new=",vertices.size()-retained)

func bones(stage: Node3D, prefix: String, far: bool) -> void:
	var file := "TravelFar.glb" if far else "Traveler.glb"
	var scene := Candidate.new()
	scene.folder = prefix
	var loaded := scene.load_body(not far)
	scene.free()
	stage.add_child(loaded)
	var stock := Candidate.read_body("res://avatar/"+file)
	stage.add_child(stock)
	var rig := loaded.get_node("Skeleton3D") as Skeleton3D
	check(loaded.find_children("*","Skeleton3D",true,false).size()==1,"Expected one human skeleton")
	var profile := SkeletonProfileHumanoid.new()
	var map := BoneMap.new()
	map.profile = profile
	var missing := PackedStringArray()
	for i in profile.bone_size:
		var name := String(profile.get_bone_name(i))
		var id := rig.find_bone(name)
		if id<0:
			missing.append(name)
		else:
			map.set_skeleton_bone_name(name,name)
			var parent := rig.get_bone_parent(id)
			var expected := profile.get_bone_parent(i)
			check((parent<0 and expected==&"") or (parent>=0 and rig.get_bone_name(parent)==expected),
				"Wrong profile parent: "+name)
	check(rig.get_bone_count()==91 and missing.is_empty(), "Expected all 56 humanoid slots")
	var axis_error := 0.
	for chain in [["Spine","Chest"],["Chest","UpperChest"],["UpperChest","Neck"],["Neck","Head"],
			["LeftShoulder","LeftUpperArm"],["LeftUpperArm","LeftLowerArm"],["LeftLowerArm","LeftHand"],
			["RightShoulder","RightUpperArm"],["RightUpperArm","RightLowerArm"],["RightLowerArm","RightHand"],
			["LeftUpperLeg","LeftLowerLeg"],["RightUpperLeg","RightLowerLeg"],["LeftLowerLeg","LeftFoot"],
			["RightLowerLeg","RightFoot"],["LeftFoot","LeftToes"],["RightFoot","RightToes"]]:
		var first := rig.get_bone_global_rest(rig.find_bone(chain[0]))
		var next := rig.get_bone_global_rest(rig.find_bone(chain[1]))
		axis_error = maxf(axis_error,rad_to_deg(first.basis.y.angle_to(next.origin-first.origin)))
	check(axis_error<.1,"Bone axes did not follow the joint chain")
	print("MAX longitudinal axis error deg ",axis_error)
	print("PROFILE ",file," ",profile.bone_size-missing.size(),"/",profile.bone_size,
		" total=",rig.get_bone_count()," missing=",missing)
	var morph := rig.get_node("Blink") as MeshInstance3D
	check(morph.get_blend_shape_count()==1 and morph.find_blend_shape_by_name("Blink")==0,"Blink morph preserved")
	var bindings := {}
	var inverse_error := 0.
	for mesh_name in ["Silk","Locks","Skin","Blink"]:
		var part := rig.get_node(mesh_name) as MeshInstance3D
		var original := stock.get_node("Skeleton3D/"+mesh_name) as MeshInstance3D
		if mesh_name=="Skin":
			skin_locality(original.mesh,part.mesh,far)
		else:
			check(geometry_equal(original.mesh,part.mesh),"Original vertices, shading and morph: "+mesh_name)
		var data := part.mesh.surface_get_arrays(0)
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var ids: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var stride := ids.size()/vertices.size()
		for bind in part.skin.get_bind_count():
			var name := String(part.skin.get_bind_name(bind))
			var id := rig.find_bone(name)
			check(id>=0,"Missing bind "+name)
			var residual := rig.get_bone_global_rest(id)*part.skin.get_bind_pose(bind)
			inverse_error = maxf(inverse_error,residual.origin.length())
			for axis in 3:
				inverse_error = maxf(inverse_error,residual.basis[axis].distance_to(Basis.IDENTITY[axis]))
			if name not in ADDED:
				continue
			for j in ids.size():
				if ids[j]==bind and weights[j]>.0001:
					if name=="Jaw":
						var point := vertices[j/stride]
						check(mesh_name=="Skin" and point.y<1.555 and point.y>1.475 and absf(point.x)<.09 and point.z>.03,"Jaw outside lower face")
					var sample := Vector4(vertices[j/stride].x,vertices[j/stride].y,vertices[j/stride].z,weights[j])
					if not bindings.has(name): bindings[name] = PackedVector4Array()
					bindings[name].append(sample)
	check(inverse_error<.00002,"Weighted skin is identity at rest")
	print("REST max bind residual ",inverse_error)
	for name in ADDED:
		var id := rig.find_bone(name)
		var rest := rig.get_bone_rest(id)
		var angle := deg_to_rad(-7. if name=="Jaw" else (6. if name.ends_with("Eye") else 10.))
		rig.set_bone_pose_rotation(id,rest.basis.get_rotation_quaternion()*Quaternion(Vector3.RIGHT,angle))
		rig.force_update_all_bone_transforms()
		var moved := rig.get_bone_global_pose(id)*rig.get_bone_global_rest(id).affine_inverse()
		var peak := 0.
		var sum := 0.
		var samples: PackedVector4Array = bindings.get(name,PackedVector4Array())
		for sample in samples:
			var point := Vector3(sample.x,sample.y,sample.z)
			peak = maxf(peak,point.distance_to(moved*point)*sample.w)
			sum += sample.w
		check(samples.size()>0 and peak>.0001 and peak<.06,"Functional limited deformation for "+name)
		print("JOINT ",name," weighted=",samples.size()," mass=",snappedf(sum,.01)," isolated peak m=",peak)
		rig.reset_bone_pose(id)
	loaded.free()
	stock.free()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):
		check(false,"Pass the generated rig directory")
		quit(1)
		return
	var stage := Node3D.new()
	root.add_child(stage)
	bones(stage,args[0],false)
	bones(stage,args[0],true)
	quit(int(failed))
