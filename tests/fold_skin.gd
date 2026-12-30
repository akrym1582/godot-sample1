extends "res://tests/axis.gd"

# The paired counterfactual uses each helper's own parent transform.
# Helper pivots coincide with their parents, so inherited gait cancels.
func patches() -> Dictionary:
	var part := actor.meshes[0]
	var a := part.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var j: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var skin := part.skin
	var names := PackedStringArray()
	var result := {}
	for k in skin.get_bind_count():
		var key := String(skin.get_bind_name(k))
		names.append(key)
		if key.begins_with("Fan") or key.begins_with("Tuck"):
			result[key] = []
			var id := actor.rig.find_bone(key)
			check(actor.rig.get_bone_name(actor.rig.get_bone_parent(id))==key.substr(4) and actor.rig.get_bone_rest(id).is_equal_approx(Transform3D.IDENTITY),"coincident "+key)
	var upper := Vector2i.ZERO
	for i in v.size():
		# Count the actual second set of influences above the old tip
		# region. The Pin preview alone cannot guarantee a moving skin.
		var local := 0.
		for k in range(8*i+4,8*i+8): local += w[k]
		var slot := 8*i+4
		for k in range(slot+1,slot+4):
			if w[k]>w[slot]: slot = k
		if v[i].y>.84 and local>.01:
			if names[j[slot]].begins_with("Tuck"): upper.x += 1
			else: upper.y += 1
		if w[slot]<.20: continue
		var row := []
		for k in range(8*i,8*i+8):
			if w[k]>.0:
				row.append([actor.rig.find_bone(names[j[k]]),skin.get_bind_pose(j[k])*v[i],w[k]])
		result[names[j[slot]]].append(row)
	print("UPPER sleeve/skirt ",upper)
	check(upper.x>400 and upper.y>100,"local deformation extends above hem and cuff")
	check(result.size()==18,"all local controls")
	for key in result:
		var patch: Array = result[key]
		check(patch.size()>=3,"weighted "+key+" "+str(patch.size()))
		result[key] = patch.slice(0,patch.size(),maxi(1,patch.size()/24))
	return result

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	actor = current_scene.model
	for near in [false,true]:
		actor.update_detail(2.8 if near else 4.55)
		var rows := patches()
		for hz in [30,60,90]:
			study(rows,near,hz)
	quit(1 if failed else 0)

func study(rows: Dictionary, near: bool, hz: int) -> void:
	var peak := Vector4.ZERO
	var settled := 0.
	var gap := Vector3.ONE
	var ids := {}
	for key in rows: ids[key] = actor.rig.find_bone(key)
	for i in 4*hz:
		var t := float(i)/hz
		var speed := 0. if t<.2 or t>=2.6 else (2.15 if t<1.2 else 8.)
		var jump := t>=1.7 and t<2.4
		actor.animate(1./hz,speed,7.-20.*(t-1.7) if jump else 0.,not jump,Vector3.UP,10./hz if t>=1.2 and t<1.5 else 0.)
		if i%(hz/30)!=0: continue
		var poses: Array[Transform3D] = []
		for k in actor.rig.get_bone_count(): poses.append(actor.rig.get_bone_global_pose(k))
		var flat := poses.duplicate()
		for id in ids.values(): flat[id] = poses[actor.rig.get_bone_parent(id)]
		var blade := bone("Pelvis").affine_inverse()
		var shifts := {}
		for key: String in rows:
			var patch: Array = rows[key]
			var side := key.right(1)
			var delta := centre(patch,poses)-centre(patch,flat)
			shifts[key] = delta
			if t>3.8: settled = maxf(settled,delta.length())
			var skirt := key.begins_with("Fan")
			var start := bone(("Thigh" if skirt else "Elbow")+side).origin
			var end := bone(("Knee" if skirt else "Hand")+side).origin
			for row in patch:
				var p := Vector3.ZERO
				for b in row: p += (poses[b[0]]*b[1])*b[2]
				var index := int(skirt)
				gap[index] = minf(gap[index],p.distance_to(Geometry3D.get_closest_point_to_segment(p,start,end)))
				var q: Vector3 = blade*p+actor.motion.rest.Pelvis
				gap.z = minf(gap.z,q.distance_to(Geometry3D.get_closest_point_to_segment(q,Vector3(.243,.9,-.014),Vector3(.517,.46,-.407))))
		for slot in 2:
			var side := "L" if slot==0 else "R"
			peak[slot] = maxf(peak[slot],shifts["TuckFold"+side].distance_to(shifts["TuckCuff"+side]))
			for k in 4:
				peak[slot+2] = maxf(peak[slot+2],shifts["Fan"+str(k)+"Hem"+side].distance_to(shifts["Fan"+str(k+1)+"Hem"+side]))
	print("LOCAL ",hz," near ",near," differential mm ",peak*1000.," rest ",settled*1000.," arm/leg/blade ",gap*1000.)
	check(peak.is_finite() and peak[peak.min_axis_index()]>.004,"differential local folds")
	check(settled<.001,"local folds relax to bind")
	check(gap.x>.024 and gap.y>.044 and gap.z>.026,"local sample clearances")
