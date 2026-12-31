extends SceneTree

const Developer := preload("res://tools/single_humanoid/single_traveler.gd")
const PARTS := ["Silk","Locks","Skin","Blink"]
var failed := false

func require(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var originals: Array[Node3D] = []
	for name: String in ["TravelFar","Traveler"]:
		var raw := Developer.read_body(args[0].path_join(name+".glb"))
		if raw == null:
			quit(1)
			return
		originals.append(raw)
		var packed := PackedScene.new()
		var path := "res://preview_data/"+name+".scn"
		if packed.pack(raw)!=OK or ResourceSaver.save(packed,path)!=OK:
			quit(1)
			return
		var restored := (ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		parity(raw,restored,name)
		restored.free()
	bind_continuity(originals[0],originals[1])
	for scene in originals:
		scene.free()
	quit(int(failed))

func parity(raw: Node3D, restored: Node3D, name: String) -> void:
	var a := raw.get_node("Skeleton3D") as Skeleton3D
	var b := restored.get_node("Skeleton3D") as Skeleton3D
	var profile := SkeletonProfileHumanoid.new()
	require(a.get_bone_count()==91 and b.get_bone_count()==91
		and restored.find_children("*","Skeleton3D",true,false).size()==1,name+" one human skeleton")
	for i in profile.bone_size:
		var id := b.find_bone(profile.get_bone_name(i))
		require(id>=0,name+" profile joint")
	for i in a.get_bone_count():
		require(a.get_bone_name(i)==b.get_bone_name(i) and a.get_bone_parent(i)==b.get_bone_parent(i)
			and a.get_bone_rest(i).is_equal_approx(b.get_bone_rest(i)),name+" skeleton parity")
	for part in PARTS:
		var before := a.get_node(part) as MeshInstance3D
		var after := b.get_node(part) as MeshInstance3D
		require(before.mesh.surface_get_arrays(0)==after.mesh.surface_get_arrays(0)
			and before.mesh.surface_get_blend_shape_arrays(0)==after.mesh.surface_get_blend_shape_arrays(0),
			name+" mesh and Blink parity "+part)
		var material_a := before.mesh.surface_get_material(0) as StandardMaterial3D
		var material_b := after.mesh.surface_get_material(0) as StandardMaterial3D
		require(material_a.roughness==material_b.roughness and material_a.cull_mode==material_b.cull_mode,
			name+" material parity "+part)
		for i in before.skin.get_bind_count():
			require(before.skin.get_bind_name(i)==after.skin.get_bind_name(i)
				and before.skin.get_bind_pose(i).is_equal_approx(after.skin.get_bind_pose(i)),name+" PackedScene bind parity")

func bind_continuity(far: Node3D, near: Node3D) -> void:
	var far_rig := far.get_node("Skeleton3D") as Skeleton3D
	var near_rig := near.get_node("Skeleton3D") as Skeleton3D
	for part in PARTS:
		var near_part := near_rig.get_node(part) as MeshInstance3D
		var far_part := far_rig.get_node(part) as MeshInstance3D
		var used := {}
		for mesh_part in [near_part,far_part]:
			var data: Array = mesh_part.mesh.surface_get_arrays(0)
			for i in data[Mesh.ARRAY_BONES].size():
				if data[Mesh.ARRAY_WEIGHTS][i]>0.:
					used[data[Mesh.ARRAY_BONES][i]] = true
		var residual := 0.
		for index in used:
			require(index<near_part.skin.get_bind_count() and index<far_part.skin.get_bind_count(),part+" index range")
			var joint := near_part.skin.get_bind_name(index)
			require(near_rig.find_bone(joint)>=0 and far_rig.find_bone(joint)>=0
				and joint==far_part.skin.get_bind_name(index),part+" retained Skin joint")
			var near_bind := near_part.skin.get_bind_pose(index)
			var far_bind := far_part.skin.get_bind_pose(index)
			residual = maxf(residual,near_bind.origin.distance_to(far_bind.origin))
			for axis in 3:
				residual = maxf(residual,near_bind.basis[axis].distance_to(far_bind.basis[axis]))
		require(residual<.000002,part+" retained Skin inverse bind")
		print("PASS preview bind ",part," used=",used.size()," max_residual=",residual)
