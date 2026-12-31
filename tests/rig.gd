extends "res://tests/movement.gd"
const Traveler = preload("res://avatar/traveler.gd")
var actor: Traveler
var capsule: CollisionShape3D

func bindings_ok() -> bool:
	var mixed := 0
	for part in actor.meshes:
		if part.skin.get_bind_count()!=80 or part.get_node(part.skeleton)!=actor.rig:
			return false
		for bind in 80:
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
		var stride := 8 if part==actor.meshes[0] else 4
		if weights.size()!=vertices.size()*stride or bones.size()!=weights.size():
			return false
		for i in vertices.size():
			var total := 0.0
			var influences := 0
			for j in stride:
				var k := stride*i+j
				if bones[k]<0 or bones[k]>=80:
					return false
				total += weights[k]
				if weights[k]>.001:
					influences += 1
			# Mesh stores each influence as UNORM16.
			if absf(total-1)>float(stride)/65535:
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

# Skin the actual boot vertices against the same terrain triangles as physics.
var sole: Array[int] = []
var points: PackedVector3Array
var joints: PackedInt32Array
var weights: PackedFloat32Array
var bind: Skin
var ids: Array[int] = []
var previous := {}
var drift: Array[float] = []

func cache_boots() -> void:
	ids.clear()
	sole.clear()
	previous.clear()
	var part := actor.meshes[0]
	var arrays := part.mesh.surface_get_arrays(0)
	points = arrays[Mesh.ARRAY_VERTEX]
	joints = arrays[Mesh.ARRAY_BONES]
	weights = arrays[Mesh.ARRAY_WEIGHTS]
	for i in points.size():
		if points[i].y < .035:
			sole.append(i)
	bind = part.skin
	for i in bind.get_bind_count():
		ids.append(actor.rig.find_bone(bind.get_bind_name(i)))
	check(sole.size()>50,"boot samples "+str(sole.size()))

func heights(stable:=false) -> Vector2:
	var pose: Array[Transform3D] = []
	for i in ids.size():
		pose.append(actor.global_transform*actor.rig.get_bone_global_pose(ids[i])*bind.get_bind_pose(i))
	var y := Vector2(INF,INF)
	var planted := {}
	for i in sole:
		var pt := Vector3.ZERO
		for k in range(i*8,i*8+8):
			pt += weights[k]*(pose[joints[k]]*points[i])
		var dist: float = pt.y-current_scene.island.ground.sample(Vector2(pt.x,pt.z))
		var side := int(points[i].x>0.)
		y[side] = minf(y[side],dist)
		if stable and absf(dist)<.004:
			planted[i] = pt
			if previous.has(i):
				drift.append(pt.distance_to(previous[i]))
	previous = planted
	return y

func contacts(label: String, count: int) -> void:
	var bottom := INF
	var top := -INF
	for i in count:
		await physics_frame
		var h := heights()
		bottom = minf(bottom,h[h.min_axis_index()])
		top = maxf(top,h[h.min_axis_index()])
	print(label," contact range m ",bottom," ",top)
	check(bottom>-.006 and top<.009,label)

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	actor = current_scene.model
	var startup_far := not actor.close
	for i in 14:
		await physics_frame
		startup_far = startup_far and not actor.close
	check(startup_far,"startup at gameplay LOD")
	capsule = current_scene.player.get_child(0)
	var rig := actor.rig
	var clips_seen := {}
	var library := actor.motion.actions
	if library:
		for action in ["Resting","Walk","Run","Dash","Launch","Rise","Fall","Land"]:
			var tracks: Dictionary = library.tracks[action]
			check(tracks.size()==16 and tracks.has("offset") and tracks.has("HandL") and tracks.has("KneeR"),"import "+action)
		clips_seen[library.active] = true
	check(rig.get_bone_count()==80 and rig.get_bone_parent(rig.find_bone("Ponytail"))==rig.find_bone("Head"),"Lite skeleton")
	var height := (capsule.shape as CapsuleShape3D).height
	for near in [true,false]:
		actor.update_detail(2.7 if near else 5.4)
		check(actor.close==near and bindings_ok(),"normalized weights and inverse binds "+str(near))
		check(triangle_count()==(242686 if near else 34492),"pose 1 and gameplay LOD count "+str(triangle_count()))
		for node in actor.meshes:
			var box := node.mesh.get_aabb()
			# The decorative sheath extends beyond the physical body.
			var radius: float = .55 if node.name=="Silk" else capsule.shape.radius
			check(box.position.y>=-.001 and box.end.y<=height and maxf(absf(box.position.x),box.end.x)<radius,"bounds "+node.name)
		actor.elapsed = 1.8
		actor.animate(0.,0.,0.,true,Vector3.UP,0.)
		check(actor.meshes[3].get_blend_shape_value(0)>.99 and actor.meshes[3].mesh.get_blend_shape_name(0)=="Blink","authored lid shape")
	for entry in [[3.34,true],[3.50,true],[3.66,false],[3.50,false]]:
		actor.update_detail(entry[0])
		check(actor.close==entry[1] and
			actor.meshes[3].get_blend_shape_value(0)>.99,"LOD preserves closed eyelids "+str(entry))
	var hip: Vector3 = actor.motion.rest.ThighL
	for v: Vector3 in [hip,hip+Vector3.BACK*3.]:
		actor.motion.leg("L",Vector4(v.x,v.y,v.z,0.),Vector3.ZERO,Quaternion.IDENTITY)
		check(rig.get_bone_global_pose(rig.find_bone("FootL")).is_finite(),"finite folded and extended IK")
	actor.elapsed = 2.1
	await frames(3)
	check(actor.meshes[3].get_blend_shape_value(0)==0 and actor.motion.state=="Idle","animated idle")
	current_scene.change_distance(-200)
	check(actor.close,"pinch restores close mesh")
	current_scene.change_distance(115.625)
	var hud := current_scene.controls as Control
	var stick: Vector2 = hud.center()
	touch(stick+Vector2.RIGHT*65,true,1)
	cache_boots()
	var min_knee := PI
	var max_knee := 0.0
	var hip_range := Vector2(INF,-INF)
	var opposition := 0
	var heel := 0.
	var toe := 0.
	var flight := 0
	var lifts := Vector2.ZERO
	var bottom := INF
	var top := -INF
	var knee := rig.find_bone("KneeR")
	var tail := rig.find_bone("Ponytail")
	var train := rig.find_bone("DrapeR")
	var idle_tail := rig.get_bone_pose_rotation(tail).get_angle()
	var idle_train := rig.get_bone_pose_rotation(train).get_angle()
	for t in 120:
		if t==60:
			touch(hud.dash_center(),true,2)
		await physics_frame
		if library:
			clips_seen[library.active] = true
		var h := heights(t%60>=18)
		bottom = minf(bottom,minf(h.x,h.y))
		top = maxf(top,minf(h.x,h.y))
		if t%60>=18:
			if t<60:
				var pelvis_x := rig.get_bone_pose_position(rig.find_bone("Pelvis")).x
				hip_range = Vector2(minf(pelvis_x,hip_range.x),maxf(pelvis_x,hip_range.y))
				var pitch := rig.get_bone_global_pose(rig.find_bone("FootR")).basis.get_euler().x
				heel = minf(heel,pitch)
				toe = maxf(toe,pitch)
				var hands := rig.get_bone_global_pose(rig.find_bone("HandR")).origin.z-rig.get_bone_global_pose(rig.find_bone("HandL")).origin.z
				var ankles := rig.get_bone_global_pose(rig.find_bone("FootR")).origin.z-rig.get_bone_global_pose(rig.find_bone("FootL")).origin.z
				if hands*ankles<0:
					opposition += 1
			lifts = lifts.max(h)
			if minf(h.x,h.y)>.009:
				flight += 1
		if t%60==59:
			var state := "Walk" if t<60 else "Run"
			check(actor.motion.state==state,state)
			print(state," flight frames ",flight," heights ",bottom," ",top," lifts ",lifts)
			check(bottom>-.006 and (top<.009 if t<60 else flight>8),state+" support and flight")
			check(minf(lifts.x,lifts.y)>(.05 if t<60 else .18),state+" alternating feet")
			drift.sort()
			print(state," vertex samples ",drift.size()," p95 mm ",drift[int(.95*drift.size())]*1000 if drift else INF)
			check(drift.size()>50 and drift[int(.95*drift.size())]<.004 and drift.max()<.03,state+" planted mesh drift")
			check(drift.size()>50 and drift[int(.95*drift.size())]<(.00014 if t<60 else .00107),"retain 0.16 planted precision "+state)
			drift.clear()
			lifts = Vector2.ZERO
			bottom = INF
			top = -INF
			flight = 0
		var flex := rig.get_bone_pose_rotation(knee).get_angle()
		min_knee = minf(min_knee,flex)
		max_knee = maxf(max_knee,flex)
	print("pelvis travel ",hip_range.y-hip_range.x," opposite arm frames ",opposition," roll ",heel," ",toe)
	check(hip_range.y-hip_range.x>.035 and opposition>=26,"weight transfer and contralateral arms")
	check(heel<-.04 and toe>.22,"heel presentation and toe off")
	check(max_knee-min_knee>1,"knee flexion")
	check(rig.get_bone_pose_rotation(tail).get_angle()>idle_tail+.19 and rig.get_bone_pose_rotation(train).get_angle()>idle_train+.24,"hair and coat trail behind sprint")
	check(current_scene.player.position.x>9.9 and actor.basis.z.dot(Vector3.RIGHT)>.99,"travel and facing")
	touch(hud.jump_center(),true,3)
	touch(hud.jump_center(),false,3)
	for i in 16:
		await physics_frame
		if library:
			clips_seen[library.active] = true
	check(actor.motion.state=="Jump" and current_scene.player.position.y>1,"airborne pose")
	touch(stick,false,1)
	touch(stick,false,2)
	check(heights().x>1. and heights().y>1.,"boots clear ground")
	var airborne_clear := true
	for i in 31:
		await physics_frame
		var h := heights()
		var low := minf(h.x,h.y)
		if library:
			clips_seen[library.active] = true
		airborne_clear = airborne_clear and low>-.006 and (not current_scene.player.is_on_floor() or low<.009)
	if "--classic-motion" not in OS.get_cmdline_user_args():
		check(clips_seen.size()==8, "all eight actions reached via stick, dash and jump")
	check(airborne_clear,"first touchdown and descent")
	check(actor.motion.state=="Land","landing compression")
	await contacts("landing and recovery",17)
	check(actor.motion.state=="Idle" and current_scene.player.is_on_floor(),"grounded recovery")
	check(capsule.position.is_equal_approx(Vector3(0,.95,0)) and capsule.shape.height==height,"physics shape independent of animation")
	current_scene.home()
	await frames(4)
	touch(stick+Vector2.UP*37,true,1)
	await contacts("partial stick",60)
	drag(stick+Vector2.RIGHT*65,1)
	await contacts("turn",36)
	touch(stick,false,1)
	await contacts("stop",20)
	current_scene.home()
	var y: float = current_scene.island.ground.sample(Vector2(0,-60))
	current_scene.player.position = Vector3(0,y+.08,-60)
	await frames(20)
	touch(stick+Vector2.UP*65,true,1)
	await contacts("uphill",90)
	check(current_scene.player.position.y>y+.5,"nonflat incline")
	drag(stick+Vector2.DOWN*65,1)
	await contacts("reverse downhill",90)
	touch(stick,false,1)
	await contacts("slope stop",18)
	current_scene.home()
	current_scene.change_distance(-200)
	await frames(10)
	check(actor.close,"close after home and zoom")
	cache_boots()
	touch(stick+Vector2.UP*65,true,1)
	await contacts("close walk",60)
	touch(stick,false,1)
	await contacts("close stop",20)
	# Fixed-step movement and skinned feet at other physics rates. Walk
	# along the open north road to avoid changes of travel from obstacles.
	var hz := Engine.physics_ticks_per_second
	for rate in [30,90]:
		Engine.physics_ticks_per_second = rate
		current_scene.home()
		await frames(rate/2)
		cache_boots()
		touch(stick+Vector2.UP*65,true,1)
		await contacts("walk at %d Hz"%rate,rate)
		check(absf(current_scene.player.position.z+2.15)<.11,"distance at %d Hz"%rate)
		touch(stick,false,1)
		await contacts("gather at %d Hz"%rate,rate/2)
	Engine.physics_ticks_per_second = hz
	quit(1 if failed else 0)
