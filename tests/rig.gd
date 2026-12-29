extends "res://tests/movement.gd"
const Traveler = preload("res://avatar/traveler.gd")
var actor: Traveler
var capsule: CollisionShape3D

func bindings_ok() -> bool:
	var mixed := 0
	for part in actor.meshes:
		if part.skin.get_bind_count()!=51 or part.get_node(part.skeleton)!=actor.rig:
			return false
		for bind in 51:
			var idx := actor.rig.find_bone(part.skin.get_bind_name(bind))
			if idx<0 or not part.skin.get_bind_pose(bind).is_equal_approx(actor.rig.get_bone_global_rest(idx).affine_inverse()):
				return false
		var arrays := part.mesh.surface_get_arrays(0)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if idx.is_empty() or idx.size()%3:
			return false
		for v in idx:
			if v<0 or v>=vertices.size() or not vertices[v].is_finite():
				return false
		if weights.size()!=vertices.size()*4 or bones.size()!=weights.size():
			return false
		for i in vertices.size():
			var total := 0.0
			var influences := 0
			for j in 4:
				var k := 4*i+j
				if bones[k]<0 or bones[k]>=51:
					return false
				total += weights[k]
				if weights[k]>.001:
					influences += 1
			# Mesh stores each influence as UNORM16.
			if absf(total-1)>4.0/65535:
				return false
			if influences>1:
				mixed += 1
	print("Blended vertices ",mixed)
	return mixed>300

func triangle_count() -> int:
	var total := 0
	for instance: MeshInstance3D in actor.meshes:
		total += instance.mesh.surface_get_array_index_len(0)
	return floori(total/3.)

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(14)
	actor = current_scene.model
	capsule = current_scene.player.get_child(0)
	var rig := actor.rig
	check(rig.get_bone_count()==51 and rig.get_bone_parent(rig.find_bone("Ponytail"))==rig.find_bone("Head"),"Lite skeleton")
	var height := (capsule.shape as CapsuleShape3D).height
	for near in [true,false]:
		actor.update_detail(2.7 if near else 5.4)
		check(actor.close==near and bindings_ok(),"normalized weights and inverse binds "+str(near))
		check(triangle_count()==(242686 if near else 26655),"pose 1 and gameplay LOD count "+str(triangle_count()))
		for node in actor.meshes:
			var box := node.mesh.get_aabb()
			# The decorative sheath extends beyond the physical body.
			var radius: float = .55 if node.name=="Silk" else capsule.shape.radius
			check(box.position.y>=-.001 and box.end.y<=height and maxf(absf(box.position.x),box.end.x)<radius,"bounds "+node.name)
		actor.elapsed = 1.8
		actor.animate(0.,0.,0.,true,Vector3.UP,0.)
		check(actor.meshes[3].get_blend_shape_value(0)>.99 and actor.meshes[3].mesh.get_blend_shape_name(0)=="Blink","authored lid shape")
	actor.elapsed = 2.1
	await frames(3)
	check(actor.meshes[3].get_blend_shape_value(0)==0 and actor.motion.state=="Idle","animated idle")
	current_scene.change_distance(-200)
	check(actor.close,"pinch restores close mesh")
	current_scene.change_distance(115.625)
	var hud := current_scene.controls as Control
	var stick: Vector2 = hud.center()
	touch(stick+Vector2.RIGHT*65,true,1)
	var grounded := true
	var min_knee := PI
	var max_knee := 0.0
	var contact := 0
	var planted := {}
	var drift := [[],[]]
	var foot := rig.find_bone("FootR")
	var knee := rig.find_bone("KneeR")
	var tail := rig.find_bone("Ponytail")
	var train := rig.find_bone("DrapeR")
	var idle_tail := rig.get_bone_pose_rotation(tail).get_angle()
	var idle_train := rig.get_bone_pose_rotation(train).get_angle()
	for t in 120:
		if t==60:
			touch(hud.dash_center(),true,2)
		await physics_frame
		if t in [24,94]:
			var state := "Walk" if t<60 else "Run"
			check(actor.motion.state==StringName(state),state)
			# Fixed 60 Hz, actual post-collision travel on the plaza. Catch
			# a frozen skeleton even if the reported animation label changes.
			var left := Vector3(.105,.1484,.3890) if t==24 else Vector3(.105,.3855,.4875)
			var right := Vector3(-.105,.1685,-.3955) if t==24 else Vector3(-.105,.2381,-.5310)
			check(rig.get_bone_global_pose(rig.find_bone("FootL")).origin.distance_to(left)<.012 and
				rig.get_bone_global_pose(foot).origin.distance_to(right)<.012,state+" sampled ankle poses")
		var flex := rig.get_bone_pose_rotation(knee).get_angle()
		min_knee = minf(min_knee,flex)
		max_knee = maxf(max_knee,flex)
		for leg in [foot,rig.find_bone("FootL")]:
			var pose := rig.get_bone_global_pose(leg)
			var y := minf((pose*Vector3(0,-.098,-.045)).y,(pose*Vector3(0,-.098,.172)).y)
			if y<-.004 or not pose.is_finite():
				grounded = false
			# Track the world-space sole during consecutive planted frames.
			# Exclude only the startup and the explicit walk/run cross-fade.
			if t%60>=18 and absf(y)<.015 and absf(pose.basis.z.y)<.06:
				var sole := actor.global_transform*(pose*Vector3(0,-.098,0))
				if planted.has(leg):
					drift[0 if t<60 else 1].append(absf(sole.x-planted[leg]))
				planted[leg] = sole.x
			else:
				planted.erase(leg)
			if absf(y)<.015:
				contact += 1
	for samples: Array in drift:
		var total := 0.
		for sample: float in samples:
			total += sample
		print("Planted foot frames ",samples.size()," mean mm ",total*1000/maxi(1,samples.size())," max m ",samples.max())
		check(samples.size()>=8 and total/samples.size()<.004 and samples.max()<.03,"foot drift during stable gait")
	check(grounded and contact>36,"sole clearance through gait blends")
	print("flex ",min_knee," ",max_knee," contacts ",contact)
	check(max_knee-min_knee>1,"knee flexion")
	check(rig.get_bone_pose_rotation(tail).get_angle()>idle_tail+.19 and rig.get_bone_pose_rotation(train).get_angle()>idle_train+.24,"hair and coat trail behind sprint")
	check(current_scene.player.position.x>11.7 and actor.basis.z.dot(Vector3.RIGHT)>.99,"travel and facing")
	touch(hud.jump_center(),true,3)
	touch(hud.jump_center(),false,3)
	await frames(16)
	check(actor.motion.state=="Jump" and current_scene.player.position.y>1,"airborne pose")
	touch(stick,false,1)
	touch(stick,false,2)
	await frames(31)
	check(actor.motion.state=="Land","landing compression")
	await frames(17)
	check(actor.motion.state=="Idle" and current_scene.player.is_on_floor(),"grounded recovery")
	check(capsule.position.is_equal_approx(Vector3(0,.95,0)) and capsule.shape.height==height,"physics shape independent of animation")
	quit(1 if failed else 0)
