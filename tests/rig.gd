extends "res://tests/movement.gd"
const Traveler = preload("res://avatar/traveler.gd")
var actor: Traveler
var capsule: CollisionShape3D

func bindings_ok() -> bool:
	var mixed := 0
	for id in ["Body","Face","Tunic","Mantle","Trousers","Hair","Boots"]:
		var part := actor.get_node(id) as MeshInstance3D
		if part.skin != actor.binding or part.get_node(part.skeleton)!=actor.rig:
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
				if bones[k]<0 or bones[k]>=actor.binding.get_bind_count():
					return false
				total += weights[k]
				if weights[k]>.001:
					influences += 1
			# Mesh stores each influence as UNORM16.
			if absf(total-1)>2.0/65535:
				return false
			if influences>1:
				mixed += 1
	print("Blended vertices ",mixed)
	return mixed>300

func triangle_count() -> int:
	var total := 0
	for instance: MeshInstance3D in actor.detailed:
		for surface in instance.mesh.get_surface_count():
			total += instance.mesh.surface_get_array_index_len(surface)
	return floori(total/3.)

func separated_panels() -> bool:
	const FORM = preload("res://avatar/haori.tres")
	for indices: PackedInt32Array in [FORM.near_faces,FORM.far_faces]:
		for i in range(0,indices.size(),3):
			var a := indices[i]
			var b := indices[i+1]
			var c := indices[i+2]
			if maxf(FORM.points[a].y,maxf(FORM.points[b].y,FORM.points[c].y))<1.24:
				var weights := [FORM.makeup[a].r,FORM.makeup[b].r,FORM.makeup[c].r]
				if weights.max()-weights.min()>=.05:
					return false
	return true

func lapels_follow_chest() -> bool:
	var arrays: Array = actor.get_node("Tunic").mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var chest := actor.rig.find_bone("Spine")
	var left := 0
	var right := 0
	for i in vertices.size():
		var p := vertices[i]
		if p.y<1.28 or p.z<.04 or absf(p.x)>.115 or colors[i].to_rgba32()!=Traveler.Outfit.TRIM.to_rgba32():
			continue
		if bones[4*i]!=chest or weights[4*i]<.999:
			return false
		if p.x<0:
			left += 1
		else:
			right += 1
	return left>20 and right>20

func lids_meet(mesh: Mesh) -> bool:
	var data := mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var pairs := 0
	for side in [-1.,1.]:
		var upper := 0.
		var lower := 0.
		var top := 0.
		var bottom := 0.
		for i in uv.size():
			if absf(uv[i].x+3.)>.9 or absf(uv[i].y)>.001 or absf(points[i].x-.0312*side)>.0002:
				continue
			var travel := (uv[i].x+3.)/70.
			if travel<0.:
				upper = points[i].y
				top = upper+travel
			elif travel>0.:
				lower = points[i].y
				bottom = lower+travel
		if upper-lower>.007 and upper-lower<.010 and top<=bottom and bottom-top<.001:
			pairs += 1
	return pairs==2

func shape_check(mesh: Mesh) -> bool:
	var shapes := mesh.surface_get_blend_shape_arrays(0)
	if shapes.size()!=2 or mesh.blend_shape_mode!=Mesh.BLEND_SHAPE_MODE_NORMALIZED:
		return false
	var base: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for shape in shapes:
		var ns: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
		for n in ns:
			if not n.is_finite() or n.length()<.98:
				return false
	var closed: PackedVector3Array = shapes[0][Mesh.ARRAY_VERTEX]
	var warm: PackedVector3Array = shapes[1][Mesh.ARRAY_VERTEX]
	# Opposing centres of the same 28-edge loop on each side.
	for pair in [[0,44],[2240,2284]]:
		var upper: int = pair[0]
		var lower: int = pair[1]
		if base[upper].y-base[lower].y<.007 or closed[upper].y>=closed[lower].y:
			return false
		if closed[upper].distance_to(closed[lower])>.0011:
			return false
	var cheek := false
	var corner := false
	for i in base.size():
		if not closed[i].is_finite() or not warm[i].is_finite():
			return false
		if base[i].y>1.59 and base[i].y<1.608 and warm[i].y-base[i].y>.001 and closed[i].y-base[i].y>.0003:
			cheek = true
		if absf(base[i].y-1.561)<.006 and warm[i].y-base[i].y>.001:
			corner = true
	return cheek and corner

func check_expression() -> void:
	var face := actor.get_node("Face") as MeshInstance3D
	check(shape_check(face.mesh),"sculpted eyelid seam and cheek and lip movement")
	check(lids_meet(face.mesh.get_meta("distant")),"distant eyelid geometry")
	var hair := actor.get_node("Hair") as MeshInstance3D
	check(hair.mesh.get_surface_count()==2 and hair.mesh.get_meta("distant").get_surface_count()==1,"near cards omitted at distance")
	var cards := hair.mesh.surface_get_arrays(1)
	check(cards[Mesh.ARRAY_INDEX].size()==14*14*6 and cards[Mesh.ARRAY_WEIGHTS].count(1.)==420,"bounded card geometry and rigid weights")
	var strands: PackedFloat32Array = hair.mesh.surface_get_arrays(0)[Mesh.ARRAY_TANGENT]
	var valid: bool = strands.size()==hair.mesh.surface_get_array_len(0)*4
	for i in range(0,strands.size(),4):
		var t := Vector3(strands[i],strands[i+1],strands[i+2])
		valid = valid and t.is_finite() and absf(t.length()-1.)<.01
	check(valid,"strand tangent frames")
	var initial := actor.elapsed
	actor.elapsed = 1.83
	actor._process(0.)
	check(face.get_blend_shape_value(0)>.99 and actor.skin.get_shader_parameter("blink")>.99 and actor.skin.get_shader_parameter("gaze").x<-.1,"blink and gaze uniforms")
	actor.elapsed = 4.
	actor._process(0.)
	check(actor.skin.get_shader_parameter("blink")==0. and actor.skin.get_shader_parameter("gaze").x>.08,"release and return glance")
	actor.elapsed = initial
	actor._process(0.)
	var bounded := true
	var previous := Vector2.ZERO
	for i in 1800:
		var gaze := Traveler.glance(i/60.)
		bounded = bounded and gaze.length()<.14 and gaze.distance_to(previous)<.032
		previous = gaze
	check(bounded,"gaze stays within cornea across loop")

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(14)
	actor = current_scene.model
	capsule = current_scene.player.get_child(0)
	var rig := actor.rig
	check(Traveler.eyelid(0)==0 and Traveler.eyelid(1.83)>.99 and Traveler.eyelid(2.)==0,"blink closes and releases")
	check(rig.get_bone_count()==17 and actor.binding.get_bind_count()==17,"17 bone shared skin")
	actor.update_detail(2.7)
	check_expression()
	check(bindings_ok(),"weights, slots and binding targets")
	check(actor.detailed.size()==8 and actor.get_node("Hair").mesh.surface_get_array_len(0)==22478,"fixed ponytail and outfit")
	check(separated_panels(),"sleeves stay separate from sash in both LODs")
	var near_count := triangle_count()
	check(lapels_follow_chest(),"both lapels bound to chest")
	var detailed := actor.get_node("Tunic").mesh as Mesh
	actor.update_detail(5.4)
	check(actor.get_node("Face").mesh.surface_get_material(0) is StandardMaterial3D,"distant face uses baked iris and vertex shading")
	var reduced := actor.get_node("Tunic").mesh as Mesh
	print("Hero triangles ",near_count," distant ",triangle_count())
	check(triangle_count()<near_count*.5,"gameplay LOD removes half the triangles")
	check(reduced.surface_get_array_index_len(0)<detailed.surface_get_array_index_len(0) and bindings_ok(),"distant indices preserve binding")
	for instance in actor.detailed:
		var near_mesh := actor.detailed[instance]
		var far_mesh := near_mesh.get_meta("distant") as Mesh
		check(far_mesh.surface_get_array_len(0)<near_mesh.surface_get_array_len(0),"compact "+instance.name)
	current_scene.change_distance(-200)
	check(not actor.distant,"close zoom selects detailed geometry")
	check(actor.get_node("Tunic").mesh==detailed,"restore detailed tunic")
	current_scene.change_distance(115.625)
	var attachment := rig.get_node("HeadSocket") as BoneAttachment3D
	check(attachment.bone_idx==rig.find_bone("Head") and attachment.has_node("Hat"),"hairpin socket")
	check(actor.motion.playback.get_current_node()=="Idle" and actor.motion.tree.active,"animated idle")
	var height := (capsule.shape as CapsuleShape3D).height
	var inside := true
	for node in actor.get_children():
		if node is MeshInstance3D:
			var box: AABB = node.mesh.get_aabb()
			inside = inside and box.position.y>=-.001 and box.end.y<=height and maxf(absf(box.position.x),box.end.x)<capsule.shape.radius
	check(inside and is_equal_approx(height,1.9) and is_equal_approx(capsule.position.y,height/2),"bind-pose bounds and capsule")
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
	var train := rig.find_bone("Cape")
	var idle_tail := actor.motion.flexion(tail)
	var idle_train := actor.motion.flexion(train)
	for t in 120:
		if t==60:
			touch(hud.dash_center(),true,2)
		await physics_frame
		if t in [24,94]:
			var state := "Walk" if t<60 else "Run"
			check(actor.motion.playback.get_current_node()==StringName(state),state)
		var flex := actor.motion.flexion(knee)
		min_knee = minf(min_knee,flex)
		max_knee = maxf(max_knee,flex)
		for leg in [foot,rig.find_bone("FootL")]:
			var pose := rig.get_bone_global_pose(leg)
			var y := minf((pose*Vector3(0,-.098,-.095)).y,(pose*Vector3(0,-.098,.189)).y)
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
	check(max_knee-min_knee>1,"knee flexion")
	check(actor.motion.flexion(tail)>idle_tail+.19 and actor.motion.flexion(train)>idle_train+.24,"hair and coat trail behind sprint")
	check(current_scene.player.position.x>11.7 and actor.basis.z.dot(Vector3.RIGHT)>.99,"travel and facing")
	touch(hud.jump_center(),true,3)
	touch(hud.jump_center(),false,3)
	await frames(16)
	check(actor.motion.playback.get_current_node()=="Jump" and current_scene.player.position.y>1,"airborne pose")
	touch(stick,false,1)
	touch(stick,false,2)
	await frames(48)
	check(actor.motion.playback.get_current_node()=="Idle" and current_scene.player.is_on_floor(),"grounded recovery")
	check(capsule.position.is_equal_approx(Vector3(0,.95,0)) and capsule.shape.height==height,"physics shape independent of animation")
	quit(1 if failed else 0)
