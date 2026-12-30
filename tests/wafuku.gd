extends "res://tests/movement.gd"

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(8)
	var actor = current_scene.model
	var coat = actor.coat
	var wrap = coat.garment
	for near in [false,true]:
		actor.update_detail(2.9 if near else 4.5)
		var a: Array = coat.mesh.mesh.surface_get_arrays(0)
		var valid:bool= a[0].size()==(44793 if near else 6132)
		var panel := 0
		var ends := 0
		for i in a[0].size():
			var total := 0.
			var tie := 0.
			var bodice := 0.
			for k in range(i*8,i*8+8):
				var id:int=a[10][k]
				var weight:float=a[11][k]
				valid = valid and id>=0 and id<337 and weight>=0.
				total+=weight
				if id>=323: tie+=weight
				elif id>=176: bodice+=weight
			valid = valid and absf(total-1.)<.0002
			if tie>0.:
				valid = valid and tie>.999
				ends+=1
			if bodice>.999: panel+=1
		print("WRAP ",near," full panel ",panel," ends ",ends)
		check(valid and ends==(1084 if near else 64) and panel>50,"garment partition and tie independence")
	for hz in [30,60,90]:
		var stable := true
		var peak := 0.
		var start := Vector3.ZERO
		for tick in hz*4:
			var walk:bool=tick>=hz and tick<hz*2
			actor.animate(1./hz,2.15 if walk else 0.,0.,true,Vector3.UP,0.)
			for i in wrap.COUNT:
				var distance:float=wrap.pos[i].distance_to(wrap.targets[i])
				stable = stable and is_finite(distance)
				if wrap.mobility[i]==0.: stable = stable and distance<.00001
				if i<wrap.N: stable = stable and distance<.00901
				else: stable = stable and distance<.55
			var hem:Vector3=wrap.pos[-1]-wrap.targets[-1]
			if tick==hz-1: start=hem
			if walk: peak=maxf(peak,hem.distance_to(start))
			if tick==hz*4-1:
				print("TIE ",hz," peak ",peak," settle ",hem.distance_to(start))
				check(peak>.01 and hem.distance_to(start)<.01,"skirt pressure and recovery")
		check(stable,"fixed seam and bounded free rows")
	# Synthetic abduction, keeping the same imported rig and material.
	# Check exchange at the seam without feeding a correction to the arm.
	current_scene.set_physics_process(false)
	current_scene.set_process(false)
	var rig:Skeleton3D=actor.rig
	var arm:=rig.find_bone("ArmR")
	var belt_stable:=true
	var seam_peak:=0.
	var support_peak:=0.
	var reaction:=0.
	rig.reset_bone_poses()
	coat.pos.clear()
	actor.tube.pos.clear()
	for i in 121:
		var angle:=sin(PI*i/120.)*.83
		var rotation:=Quaternion(Vector3.FORWARD,angle)
		rig.set_bone_pose_rotation(arm,rotation)
		actor.tube.step(actor.motion,1./60.)
		coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./60.)
		var raw:Transform3D=rig.get_bone_global_pose(arm)*actor.meshes[0].skin.get_bind_pose(4)
		support_peak=maxf(support_peak,raw.origin.distance_to(coat.frames[4].origin))
		reaction=maxf(reaction,actor.tube.return_load)
		for index in wrap.STITCHES:
			seam_peak=maxf(seam_peak,wrap.pos[index].distance_to(wrap.targets[index]))
		for j in wrap.W:
			belt_stable=belt_stable and wrap.pos[j].distance_to(wrap.targets[j])<.00001
		belt_stable=belt_stable and rig.get_bone_pose_rotation(arm).is_equal_approx(rotation)
		if "--inspect" in OS.get_cmdline_user_args() and i in [0,30,60,90,120]:
			var eye:=Camera3D.new()
			current_scene.add_child(eye)
			eye.current=true
			eye.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
			eye.fov=43.
			var center:Vector3=current_scene.player.position+Vector3.UP*1.14
			eye.position=center+Vector3(.48,.06,-1.68)
			eye.look_at(center)
			eye.force_update_transform()
			await process_frame
			await process_frame
			RenderingServer.force_draw(false,1./60.)
			root.get_texture().get_image().save_jpg("res://build/shoulder%d.jpg"%i,.96)
			eye.free()
	print("SEAM mm ",seam_peak*1000.," support ",support_peak*1000.," pressure ",reaction*1000.)
	check(belt_stable and seam_peak>.0005 and seam_peak<.0091,"shoulder load without changing waist or arm")
	check(support_peak>.0001 and support_peak<.012,"fabric support receives panel displacement")
	# A static material probe enters, then leaves the pleat rail.
	var samples:Array[Transform3D]=[]
	samples.resize(coat.frames.size())
	samples.fill(Transform3D.IDENTITY)
	for row in actor.tube.H:
		actor.tube.pos[row*24+18]=Vector3(-.29,.9,-.04)
	wrap.separate(actor.tube,1./60.,Transform3D.IDENTITY,samples,true)
	var compressed:float=actor.tube.return_load
	check(compressed>.01 and samples[52].origin.x<-.01 and samples[5].origin==Vector3.ZERO,"reaction confined to cloth")
	for row in actor.tube.H:
		actor.tube.pos[row*24+18]=Vector3.ZERO
	for i in 20:
		samples.fill(Transform3D.IDENTITY)
		wrap.separate(actor.tube,1./60.,Transform3D.IDENTITY,samples,false)
	check(actor.tube.return_load<.00001,"cloth releases without adhesion")
	quit(1 if failed else 0)
