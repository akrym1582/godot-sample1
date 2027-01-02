extends "res://tools/single_humanoid/tailored_view.gd"
const Hero := preload("res://avatar/humanoid_traveler.gd")
const Audit := preload("res://tests/arm_coverage.gd")

func cross_section(points: PackedVector3Array) -> Array:
	var result := []
	for h in [1.29,1.20,1.11,1.02]:
		var edges: Array[float] = [0.,0.,0.,0.]
		for p: Vector3 in points:
			if absf(p.y-h)<.016 and absf(p.x)>.09 and absf(p.x)<.62:
				edges[0]=maxf(edges[0],p.x*1000.)
				edges[1]=maxf(edges[1],-p.x*1000.)
				edges[2]=maxf(edges[2],p.z*1000.)
				edges[3]=maxf(edges[3],-p.z*1000.)
		result.append(edges)
	return result

func apply_points(mesh: MeshInstance3D, actor: Node3D) -> PackedVector3Array:
	if actor is Hero:
		var arrays := mesh.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[0]
		var joints: PackedInt32Array = arrays[10]
		var weights: PackedFloat32Array = arrays[11]
		var transforms = actor.coat.frames
		var posed := PackedVector3Array()
		posed.resize(points.size())
		for i in points.size():
			var p := Vector3.ZERO
			for k in range(i*8,i*8+8):
				if weights[k]>0.: p+=(transforms[joints[k]]*points[i])*weights[k]
			posed[i]=p
		return posed
	var geometry := mesh.bake_mesh_from_current_skeleton_pose()
	assert(geometry)
	var points: PackedVector3Array = geometry.surface_get_arrays(0)[0].duplicate()
	var tr: Transform3D = actor.global_transform.affine_inverse()*mesh.global_transform
	for i in points.size(): points[i]=tr*points[i]
	return points

func report(mode: String, tick: int, actor: Node3D, mesh: MeshInstance3D, out: String) -> void:
	var data := cross_section(apply_points(mesh,actor))
	var result := {"mode":mode,"tick":tick,"display":data}
	if mode!="off":
		var cloth=actor.coat.continuous
		result.proxy=cross_section(cloth.pos)
		var edge_peak := 0.
		for pieces in cloth.steps_by_side:
			for edge in pieces:
				edge_peak=maxf(edge_peak,cloth.pos[int(edge.x)].distance_to(cloth.pos[int(edge.y)])/edge.z)
		result.edge_peak=edge_peak
		result.native=actor.panel_status()
		if tick==120:
			var coverage = Audit.new(actor,true,true)
			var draw: Array=coverage.sample(actor)
			dump(out+"/"+mode+".faces",[coverage.segments,coverage.skin[12],coverage.faces,draw[0],draw[2]])
	print("OUTWARD ",JSON.stringify(result))

func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var modes := ["stock"]
	root.size=Vector2i(768,432)
	var entry := Registry.default_model()
	var game := start_game(entry,true)
	game.set_physics_process(false)
	var base: Node3D = game.model
	base.rig.reset_bone_poses()
	base.rig.force_update_all_bone_transforms()
	base.meshes[3].set_blend_shape_value(0,0.)
	var parent := base.get_parent()
	var eye := Camera3D.new()
	eye.fov=36.
	game.add_child(eye)
	eye.make_current()
	game.controls.get_parent().modulate.a=0.
	RenderingServer.render_loop_enabled=false
	base.hide()
	var raw: Node3D = (load(entry.near) as PackedScene).instantiate()
	parent.add_child(raw)
	raw.transform=base.transform
	var rig: Skeleton3D=raw.get_node("Skeleton3D")
	rig.reset_bone_poses()
	rig.force_update_all_bone_transforms()
	await process_frame
	report("off",0,raw,rig.get_node("Silk"),out)
	for i in 2:
		aim(eye,raw,[0.,PI*.5][i])
		photo(out+"/off-"+str(i)+".jpg")
	raw.free()
	for mode in modes:
		var actor := Hero.new()
		actor.registration=entry
		parent.add_child(actor)
		actor.transform=base.transform
		actor.update_detail(2.65)
		actor.rig.reset_bone_poses()
		actor.rig.force_update_all_bone_transforms()
		actor.meshes[3].set_blend_shape_value(0,0.)
		for i in range(1,121):
			actor.tube.step(actor.motion,1./60.,0.)
			actor.coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./60.)
			if i in [1,15,120]:
				await process_frame
				report(mode,i,actor,actor.coat.mesh,out)
			if i==1 or i==120:
				for view in 2:
					aim(eye,actor,[0.,PI*.5][view])
					photo(out+"/"+mode+"-"+str(i)+"-"+str(view)+".jpg")
		assert(actor.panel_status()[1]>=120)
		actor.free()
	quit()
