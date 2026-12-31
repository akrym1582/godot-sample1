extends "res://tests/movement.gd"

var hud: Control

func at(p: Vector2) -> Vector2:
	return hud.get_global_transform_with_canvas()*p

func long_press(p: Vector2, pressed: bool, id: int) -> void:
	var event := InputEventScreenTouch.new()
	event.position = p
	event.index = id
	event.pressed = pressed
	event.long_press = true
	root.push_input(event,true)

func check_long_press_reflow(ui: Control) -> void:
	ui.place(Rect2(0,0,960,540))
	await frames(2)
	var stick: Vector2 = hud.center()+Vector2.UP*55
	var before := at(stick)
	touch(before,true,1)
	var direction: Vector2 = hud.stick
	long_press(at(stick+Vector2.RIGHT*40),true,1)
	check(hud.stick_id==1 and hud.stick==direction,"long press preserves the existing stick owner")
	long_press(before,false,1)
	check(hud.stick_id==-1,"long press release clears the original owner")
	touch(before,true,1)
	check(hud.stick_id==1,"fresh stick down before rotation")
	ui.place(Rect2(0,0,540,960))
	await frames(2)
	var view := at(hud.size*Vector2(.65,.45))
	check(hud.stick_id==-1 and hud.fingers.is_empty(),"rotation releases the held stick")
	long_press(view,true,1)
	drag(view+Vector2(25,10),1)
	check(hud.stick_id==-1 and hud.fingers.is_empty(),"rotated long press cannot reacquire the camera")
	long_press(view,false,1)
	touch(view,true,1)
	check(hud.fingers.has(1),"new press reusing the same index can orbit after rotation")
	touch(view,false,1)
	check(hud.fingers.is_empty(),"new press releases normally after rotation")
	ui.place(root.get_visible_rect())
	await frames(2)
	current_scene.home()

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(8)
	var limit := Engine.max_fps
	var drawing := RenderingServer.render_loop_enabled
	current_scene.suspend_frames()
	current_scene.suspend_frames()
	check(not RenderingServer.render_loop_enabled and Engine.max_fps==15,"no presentation while paused")
	current_scene.restore_frames()
	current_scene.restore_frames()
	check(RenderingServer.render_loop_enabled==drawing and Engine.max_fps==limit,"restore previous renderer settings")
	hud = current_scene.controls
	var ui := current_scene.ui as Control
	var actor := current_scene.player as CharacterBody3D
	var camera := current_scene.arm as SpringArm3D
	var notices := ui.get_node("Notices") as Control
	var initial := current_scene.model as Node3D
	var expected_bones := 80 if "--legacy-rig" in OS.get_cmdline_user_args() else 91
	check(initial.meshes.size()==4 and initial.rig.get_bone_count()==expected_bones,"fixed hero")
	await check_long_press_reflow(ui)
	for shown in [true,false]:
		var meter := at(hud.STATS.get_center())
		touch(meter,true,5)
		touch(meter,false,5)
		check(hud.stats==shown and hud.fingers.is_empty(),"local stats toggle "+str(shown))
	for low in [true,false]:
		var button := at(Vector2(hud.size.x-260,50))
		touch(button,true,6)
		touch(button,false,6)
		await frames(2)
		check(hud.eco==low and (root.scaling_3d_scale<.8)==low,"quality touch "+str(low))
	var desktop := DisplayServer.get_name()!="headless"
	# Dummy rendering returns zero transforms, so verify GPU data under Xvfb.
	if desktop:
		check_batches(current_scene.island)
	for screen: Vector2i in [Vector2i(960,540),Vector2i(540,960),Vector2i(440,960),Vector2i(1050,500),Vector2i(820,720)]:
		if desktop:
			root.size = screen
			await frames(6)
			check(root.size==screen,"window size "+str(screen))
			check(await capture("game-%dx%d"%[screen.x,screen.y]),"gameplay")
		var area := root.get_visible_rect() if desktop else Rect2(Vector2.ZERO,screen)
		var inset := Vector2(45,86) if screen.x<screen.y else Vector2(94,17)
		var safe := Rect2(inset,area.size-inset-Vector2(21,41))
		ui.place(safe)
		await frames(2)
		var bounds := Rect2(at(Vector2.ZERO),at(hud.size)-at(Vector2.ZERO))
		check(bounds.is_equal_approx(safe),"asymmetric cutout bounds")
		var was := actor.position
		var stick := at(hud.center()+Vector2.UP*55)
		var view := at(hud.size*Vector2(.62,.39))
		touch(stick,true,1)
		touch(at(hud.dash_center()),true,2)
		touch(view,true,3)
		drag(view+Vector2(25,10),3)
		touch(view+Vector2(86,10),true,4)
		drag(view+Vector2(120,10),4)
		await frames(4)
		check(hud.stick_id==1 and hud.dash_id==2 and hud.fingers.size()==2 and actor.position.distance_to(was)>.2,"four contacts")
		var angle := camera.rotation
		var distance: float = current_scene.distance
		ui.place(area)
		for id in range(1,5):
			drag(Vector2(8,9),id)
			touch(Vector2(8,9),false,id)
		await frames(2)
		var stopped := actor.position
		await frames(4)
		check(hud.stick_id==-1 and hud.dash_id==-1 and hud.fingers.is_empty() and not hud.jump,"all captures released")
		check(actor.position.distance_to(stopped)<.01 and stopped.length()>.1,"position retained")
		check(camera.rotation==angle and distance==current_scene.distance and current_scene.model==initial,"view and hero retained")
		ui.place(safe)
		touch(at(Vector2(100,50)),true)
		touch(at(Vector2(100,50)),false)
		await frames(3)
		check(notices.visible,"open licenses in safe rect")
		ui.place(area)
		await frames(2)
		check(notices.visible and notices.size.is_equal_approx(ui.size),"notice panel reflows")
		if desktop and screen.x in [960,540]:
			check(await capture("notice-%d"%screen.x),"notices")
		touch(at(Vector2(100,50)),true)
		touch(at(Vector2(100,50)),false)
		await frames(2)
		check(not notices.visible,"close licenses after reflow")
		current_scene.home()
		await frames(4)
	quit(1 if failed else 0)

func check_batches(island: Node3D) -> void:
	var centers := {}
	var total := 0
	var groups := 0
	for view in island.get_node("Generated").get_children():
		if view is MultiMeshInstance3D and view.get_meta("flora_id",100)<4:
			groups += 1
			for i in view.multimesh.instance_count:
				centers[view.multimesh.get_instance_transform(i).origin] = view.custom_aabb.get_center()
	var matched := true
	var draws := 0
	for view in island.get_node("Generated").get_children():
		if view is MultiMeshInstance3D and view.multimesh.use_custom_data:
			draws += 1
			for i in view.multimesh.instance_count:
				var p: Vector3 = view.multimesh.get_instance_transform(i).origin
				var data: Color = view.multimesh.get_instance_custom_data(i)
				if centers.get(p)!=Vector3(data.r,data.g,data.b) or view.multimesh.get_instance_color(i)!=Color.WHITE:
					matched = false
				centers.erase(p)
				total += 1
	print("Tree batches ",groups," near / ",draws," far")
	check(total==246 and matched and centers.is_empty() and draws<groups,"far silhouettes retain near centres, position and tint")
