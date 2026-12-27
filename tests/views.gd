extends "res://tests/smoke_test.gd"

func run() -> void:
	print("VSync mode ",DisplayServer.window_get_vsync_mode()," fixed rate ",Engine.physics_ticks_per_second)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var start := Time.get_ticks_msec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await RenderingServer.frame_post_draw
	print("First scene frame ms ",Time.get_ticks_msec()-start)
	var sites := {
		"village": Vector4(0,2,0,-0.10),
		"railing": Vector4(0,-101.45,0,-0.29),
		"hill": Vector4(0,-95,PI,-0.39),
		"beach": Vector4(0,129,PI+0.2,-0.18),
		"forest": Vector4(-59,-2.4,1.93,-0.16),
		"flowers": Vector4(67,1.5,-1.98,-0.22)
	}
	for portrait in [false,true]:
		root.size = Vector2i(540,960) if portrait else Vector2i(960,540)
		await process_frame
		for key: String in sites:
			var p: Vector4 = sites[key]
			var y: float = current_scene.island.ground.sample(Vector2(p.x,p.y))
			current_scene.player.position = Vector3(p.x,y+0.08,p.y)
			current_scene.arm.rotation = Vector3(p.w,p.z,0)
			current_scene.model.rotation.y = p.z+PI
			for i in 4:
				await physics_frame
			await RenderingServer.frame_post_draw
			print("Camera ",key," ",root.size," ",root.get_camera_3d().global_transform)
			start = Time.get_ticks_msec()
			var cpu := 0.0
			var gpu := 0.0
			for i in 10:
				await RenderingServer.frame_post_draw
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			print(key," ",root.size," 10 frames ms ",Time.get_ticks_msec()-start,
				" viewport CPU/GPU ms ",cpu/10.0,"/",gpu/10.0,
				" draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				" primitives ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
				" static bytes ",Performance.get_monitor(Performance.MEMORY_STATIC))
			if not await capture(key+("-portrait" if portrait else "")):
				quit(1)
				return
	quit()
