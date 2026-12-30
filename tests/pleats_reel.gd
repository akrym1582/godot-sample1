extends "res://tests/movement.gd"

# Keep the camera parallel to the path, never to the moving hand.
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--tube"): args.remove_at(args.find("--tube"))
	if args.has("--wafuku"): args.remove_at(args.find("--wafuku"))
	if args.has("--kosode"): args.remove_at(args.find("--kosode"))
	var record := args.size()==3 and args[0]=="--poses"
	var rate := int(args[1]) if record else 60
	assert(rate in [30,60,90])
	Engine.physics_ticks_per_second = rate
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(rate*2/3+(int(args[2]) if record else 0))
	var hud: Control = current_scene.controls
	var origin: Vector2 = hud.center()
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	current_scene.change_distance(-200)
	eye.fov = 40.
	eye.current = true
	var folder := "res://build/pleats"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in 210:
		match i:
			6,75,147: touch(origin+Vector2.UP*65,true,1)
			47,129,182: touch(origin,false,1)
			88: touch(hud.dash_center(),true,2)
			103: touch(hud.jump_center(),true,3)
			105: touch(hud.jump_center(),false,3)
			118: touch(hud.dash_center(),false,2)
			168: drag(origin+Vector2.RIGHT*65,1)
		await frames(rate/30)
		if record:
			var table := []
			var rig: Skeleton3D = current_scene.model.rig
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
		var aim: Vector3 = current_scene.player.position+Vector3.UP*.79
		var offset := Vector3(-.14,.06,-1.63)
		if i>=70: offset = Vector3(-1.84,.04,.07)
		if i>=140: offset = Vector3(.25,.05,1.69)
		eye.position = aim+offset
		eye.look_at(aim)
		RenderingServer.force_draw(false,1./30.)
		print("FRAME ",i," ",current_scene.player.position)
		if root.get_texture().get_image().save_jpg(folder+"/%04d.jpg"%i,.96)!=OK:
			quit(1)
			return
	quit()
