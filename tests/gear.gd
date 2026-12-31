extends "res://tests/movement.gd"

const Gear = preload("res://avatar/aoi.gd")

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(8)
	var actor = current_scene.model
	var rig: Skeleton3D = actor.rig
	var hud = current_scene.controls
	var hip: int = actor.motion.ids.Pelvis
	var sword := rig.find_bone("Katana")
	var tip := Vector3(.513377,.471527,-.405937)
	var ok := true
	var view := Camera3D.new()
	current_scene.add_child(view)
	view.current = true
	var stick: Vector2 = hud.center()
	for i in 90:
		match i:
			10: touch(stick+Vector2.UP*64,true,1)
			27: touch(hud.dash_center(),true,2)
			35: touch(hud.jump_center(),true,3)
			37: touch(hud.jump_center(),false,3)
			57: drag(stick+Vector2.RIGHT*64,1)
			68:
				touch(stick,false,1)
				touch(hud.dash_center(),false,2)
		await frames(2)
		actor.update_detail(3. if i<60 else 5.)
		var belt := rig.get_bone_global_pose(hip)*rig.get_bone_global_rest(hip).affine_inverse()
		var mount := belt.affine_inverse()*rig.get_bone_global_pose(sword)*rig.get_bone_global_rest(sword).affine_inverse()
		ok = ok and (mount*tip).distance_to(Vector3(.30467,.78024,-.70883))<.001
		for p in actor.coat.pos:
			ok = ok and p.is_finite()
		if DisplayServer.get_name()!="headless" and i in [8,24,48,83]:
			var target: Vector3 = actor.global_position+Vector3.UP*.95
			view.global_position=target+actor.global_basis*Vector3(1.98,.15,.48)
			view.look_at(target)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("user://gear%d.jpg"%i,.94)
	check(ok,"hip-relative mount in both LODs and finite moving cloth")
	for i in 10:
		var p: Vector3 = Gear.POINTS[i].lerp(Gear.POINTS[i+1],.5)+Vector3.RIGHT*.008
		check(Gear.push(p).x>0,"outward contact %d"%i)
	check(Gear.push(Vector3.LEFT)==Vector3.ZERO,"no distant force")
	quit(1 if failed else 0)
