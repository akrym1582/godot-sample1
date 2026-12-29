extends SceneTree
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var start := Time.get_ticks_usec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await RenderingServer.frame_post_draw
	print("First ms ",(Time.get_ticks_usec()-start)/1000.)
	for eco in [true,false]:
		current_scene.quality(eco)
		for p: Vector4 in [Vector4(0,2,0,-.1),Vector4(0,-95,PI,-.39),Vector4(-59,-2.4,1.93,-.16),Vector4(0,129,PI+.2,-.18)]:
			var y: float = current_scene.island.ground.sample(Vector2(p.x,p.y))
			current_scene.player.position = Vector3(p.x,y+.08,p.y)
			current_scene.arm.rotation = Vector3(p.w,p.z,0)
			current_scene.model.rotation.y = p.z+PI
			for i in 16:
				await RenderingServer.frame_post_draw
			var times: Array[float] = []
			start = Time.get_ticks_usec()
			for i in 40:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				times.append((now-start)/1000.)
				start = now
			times.sort()
			print("BENCH ",eco," ",p.y," ",(times[19]+times[20])/2," ",times[37]," ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," ",Performance.get_monitor(Performance.MEMORY_STATIC))
	quit()
