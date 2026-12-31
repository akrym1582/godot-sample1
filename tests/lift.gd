extends "res://tests/movement.gd"

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(8)
	var actor=current_scene.model
	var coat=actor.coat
	var rig:Skeleton3D=actor.rig
	var arm:=rig.find_bone("ArmR")
	current_scene.set_physics_process(false)
	current_scene.set_process(false)
	rig.reset_bone_poses()
	coat.pos.clear()
	actor.tube.pos.clear()
	var args:=OS.get_cmdline_user_args()
	var roll:=args.has("--twist")
	var wrist:=args.has("--wrist") or roll
	var record:=args.has("--poses")
	var far:=args.has("--far")
	actor.update_detail(4.55 if far else 2.5)
	var eye:=Camera3D.new()
	current_scene.add_child(eye)
	eye.current=true
	eye.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.fov=43.
	var center:Vector3=current_scene.player.position+Vector3.UP*1.14
	eye.position=center+Vector3(.48,.06,-1.68)
	eye.look_at(center)
	eye.force_update_transform()
	if wrist:
		var focus:=center+Vector3(.51,.085,0)
		eye.position=focus+Vector3(.23,.04,-.92)
		eye.look_at(focus)
		eye.force_update_transform()
	var folder:=("res://build/wrist" if wrist else "res://build/raise")+("far" if far else "near")
	if roll: folder="res://build/turn"+("far" if far else "near")
	if not record: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for joint in ["ArmR","ElbowR","HandR","ArmL","ElbowL","HandL"]:
		print("BIND ",joint," ",actor.motion.rest[joint])
	var hz:=60
	if args.has("--rate"): hz=int(args[args.find("--rate")+1])
	var t:=0
	for i in 210:
		while t<=roundi(float(i)*hz/30.):
			var f:=float(t)*30./hz
			# Imported arm starts slightly abducted. Reach 45 and 90 degrees.
			var lift:=.48*smoothstep(4.,21.,f)+.78*smoothstep(53.,75.,f)
			lift*=1.-smoothstep(138.,163.,f)
			var swing:=.7*(smoothstep(163.,174.,f)-2.*smoothstep(174.,193.,f)+smoothstep(193.,209.,f))
			rig.set_bone_pose_rotation(arm,Quaternion(Vector3.RIGHT,swing)*Quaternion(Vector3.FORWARD,lift))
			if wrist:
				var bend:=.54*(smoothstep(24.,32.,f)-2.*smoothstep(35.,45.,f)+smoothstep(46.,52.,f))
				bend+=.54*(smoothstep(78.,89.,f)-2.*smoothstep(91.,108.,f)+smoothstep(110.,120.,f))
				rig.set_bone_pose_rotation(rig.find_bone("HandR"),Quaternion(Vector3.RIGHT,bend))
			if roll:
				var angle:=1.26*smoothstep(0.,18.,f)
				var turn:=smoothstep(31.,47.,f)-2.*smoothstep(51.,76.,f)+smoothstep(81.,96.,f)
				var twist:=smoothstep(103.,119.,f)-2.*smoothstep(122.,153.,f)+smoothstep(156.,172.,f)
				var axis:Vector3=(actor.motion.rest.HandR-actor.motion.rest.ElbowR).normalized()
				rig.set_bone_pose_rotation(arm,Quaternion(Vector3.FORWARD,angle))
				rig.set_bone_pose_rotation(rig.find_bone("HandR"),Quaternion(Vector3.DOWN,turn*1.00))
				rig.set_bone_pose_rotation(rig.find_bone("ElbowR"),Quaternion(axis,twist*.94))
			actor.tube.step(actor.motion,1./hz)
			coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./hz)
			t+=1
		if args.has("--quick") and i not in [0,40,75,135,174,193]: continue
		if i in [0,40,75,135]:
			print("REACH ",i," ",rig.get_bone_global_pose(actor.motion.ids.HandR).origin)
		if record:
			var table := []
			var skin: Skin = current_scene.model.meshes[0].skin
			for k in skin.get_bind_count():
				var a := rig.get_bone_global_pose(rig.find_bone(skin.get_bind_name(k)))*skin.get_bind_pose(k)
				var rows := []
				for v in [a.basis.x,a.basis.y,a.basis.z,a.origin]:
					rows.append([v.x,v.y,v.z])
				table.append(rows)
			for a: Transform3D in (current_scene.model.tube.cloth_frames if current_scene.model.tube else []):
				var rows := []
				for v in [a.basis.x,a.basis.y,a.basis.z,a.origin]:
					rows.append([v.x,v.y,v.z])
				table.append(rows)
			if current_scene.model.coat:
				var extra:Array=current_scene.model.coat.frames.slice(80)
				if current_scene.model.coat.garment:
					# Garment-only supports must not move the arm in the audit.
					for joint in current_scene.model.coat.Cuff.AUDIT: extra.append(current_scene.model.coat.frames[joint])
				for a: Transform3D in extra:
					var rows := []
					for v in [a.basis.x,a.basis.y,a.basis.z,a.origin]:
						rows.append([v.x,v.y,v.z])
					table.append(rows)
			print("POSE ",i," ",JSON.stringify(table))
			continue
		await process_frame
		RenderingServer.force_draw(false,1./30.)
		if root.get_texture().get_image().save_jpg(folder+"/%04d.jpg"%i,.94)!=OK:
			quit(1)
			return
	quit()
