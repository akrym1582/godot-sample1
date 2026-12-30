extends "res://tests/rig.gd"
const Aoi = preload("res://avatar/aoi.gd")

const TIPS := {"FoldL":"DrapeL","FoldR":"DrapeR","CuffL":"FoldL","CuffR":"FoldR","HemL":"ThighL","HemR":"ThighR","TailTip":"Ponytail"}

# Cache actual distal cloth vertices and their skin weights at each LOD.
func edges() -> Array:
	var rows := []
	for part in [actor.meshes[0],actor.meshes[1]]:
		var arrays: Array = part.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var j: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var skin: Skin = part.skin
		var stride := 8 if part==actor.meshes[0] else 4
		var selected := {}
		var parent := PackedInt32Array()
		for k in skin.get_bind_count():
			var key := String(skin.get_bind_name(k))
			parent.append(actor.rig.get_bone_parent(actor.rig.find_bone(key)) if key.begins_with("Tuck") or key.begins_with("Fan") else actor.rig.find_bone(key))
		for i in v.size():
			# The exporter splits the original first influence among
			# coincident children. Sum it before selecting the patch.
			var first := parent[j[stride*i]]
			var key := String(actor.rig.get_bone_name(first))
			key = key.replace("Rib","Fold").replace("Leaf","Cuff")
			if key not in TIPS: continue
			var total := 0.
			for k in range(i*stride,i*stride+stride):
				if parent[j[k]]==first: total += w[k]
			if total<.6:
				continue
			selected[key] = selected.get(key,0)+1
			# Check every strongly weighted left sleeve vertex against
			# the scabbard, including aliases on the back edge.
			if key not in ["FoldL","CuffL"] and (selected[key]-1)%11:
				continue
			var row := [key]
			for k in range(i*stride,i*stride+stride):
				if w[k]>.0:
					row.append([actor.rig.find_bone(skin.get_bind_name(j[k])),skin.get_bind_pose(j[k])*v[i],w[k]])
			rows.append(row)
		print("Tip weights ",selected)
	return rows

func clearance(rows: Array) -> bool:
	var sk := actor.rig
	var poses: Array[Transform3D] = []
	for i in sk.get_bone_count():
		var p := sk.get_bone_global_pose(i)
		if not p.is_finite() or absf(p.basis.determinant()-1.)>.001:
			return false
		poses.append(p)
	var pelvis := poses[sk.find_bone("Pelvis")].affine_inverse()
	var spine := poses[sk.find_bone("Spine")].affine_inverse()
	var head := poses[sk.find_bone("Head")].affine_inverse()
	for row: Array in rows:
		var pt := Vector3.ZERO
		for k in range(1,row.size()):
			var v: Array = row[k]
			pt += (poses[v[0]]*v[1])*v[2]
		if not pt.is_finite() or pt.y<.12:
			return false
		# Conservative inner volumes. These catch deep penetration, not
		# every surface intersection between folds.
		if row[0] in ["CuffL","FoldL"]:
			# Centreline sampled from Katana-weighted geometry in rest space.
			var local: Vector3 = pelvis*pt + actor.motion.rest.Pelvis
			var blade := Geometry3D.get_closest_point_to_segment(local,Aoi.POINTS[5],Aoi.POINTS[10])
			if local.distance_to(blade)<.026:
				print("scabbard ",local," ",actor.motion.clock," ",actor.motion.state," ",actor.motion.sway," ",actor.motion.amount," ",actor.motion.run," ",actor.motion.phase)
				return false
		if row[0]=="TailTip" and (head*pt).z>-.04 and (head*pt).y>-.06:
			return false
		if row[0].begins_with("Fold") and pt.distance_to(poses[sk.find_bone("Hand"+row[0].right(1))].origin)<.024:
			print("hand ",pt," ",actor.motion.clock)
			return false
		if (row[0].begins_with("Cuff") or row[0].begins_with("Fold")) and absf((spine*pt).x)<.10 and absf((spine*pt).z)<.066:
			return false
		if row[0].begins_with("Hem"):
			var hip := poses[sk.find_bone("Thigh"+row[0].right(1))].affine_inverse()*pt
			if Vector2(hip.x,hip.z).length()<.044:
				return false
	return true

func exercise(pattern: Array, near: bool) -> void:
	actor.update_detail(2.8 if near else 4.55)
	var rows := edges()
	var active := {}
	for row in rows:
		active[row[0]] = 0.
	check(active.size()==7,"both folds, cuffs, pleats and tail weighted")
	# Measure relative to relaxed elbows, where the hanging sleeve already
	# has a small bend. Rest is not the identity transform.
	for n in 100:
		actor.animate(1./60.,0.,0.,true,Vector3.UP,0.)
	var idle_pose := {}
	for key in TIPS:
		idle_pose[key] = actor.rig.get_bone_pose_rotation(actor.rig.find_bone(key))
	var safe := true
	var t := 0.
	var i := 0
	var residual := 0.
	var decay := 0.
	var turn := 0.
	while t<4.:
		var dt: float = pattern[i%pattern.size()]
		var speed := 0. if t<.15 or t>2.35 else (2.15 if t<.85 else 8.)
		var jump := t>=1.32 and t<2.04
		var yaw := 11.*dt if t>1. and t<1.22 else 0.
		actor.animate(dt,speed,7.-19.*(t-1.32) if jump else 0.,not jump,Vector3.UP,yaw)
		safe = safe and clearance(rows)
		for key in active:
			var q := actor.rig.get_bone_pose_rotation(actor.rig.find_bone(key))
			active[key] = maxf(active[key],q.get_angle())
			if t>2.42 and t<2.55:
				residual = maxf(residual,q.get_angle())
			if t>3.85:
				decay = maxf(decay,q.angle_to(idle_pose[key]))
		turn = maxf(turn,absf(actor.motion.sway))
		i += 1
		t += dt
	print("rate ",pattern," near ",near," peak radians ",active," residual ",residual," settled ",decay)
	check(safe,"finite skin and inner volume clearance")
	check(turn>.25 and residual>.03 and decay<.004,"inertia after release and settle")
	for key in active:
		check(active[key]>.025 and active[key]<.82,"bounded independent motion "+key)

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(8)
	actor = current_scene.model
	for key in TIPS:
		var idx := actor.rig.find_bone(key)
		check(idx>=0,"joint present "+key)
		check(actor.rig.get_bone_parent(idx)==actor.rig.find_bone(TIPS[key]),"driver "+key)
	for near in [false,true]:
		for pattern in [[1./60.],[1./30.],[1./120.,1./48.,1./24.,1./60.,1./90.]]:
			exercise(pattern,near)
	actor.animate(.08,8.,0.,true,Vector3.UP,.24)
	var prior := actor.rig.get_bone_global_pose(actor.rig.find_bone("CuffL"))
	actor.update_detail(5.)
	check(prior.is_equal_approx(actor.rig.get_bone_global_pose(actor.rig.find_bone("CuffL"))),"LOD keeps active cloth pose")
	quit(1 if failed else 0)
