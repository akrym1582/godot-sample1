extends "res://tests/kaykit_jump.gd"
## Render identical Motion Lab frames with the old and review Far skin.
const Registry := preload("res://motion_lab/model_registry.gd")
const CONTROL := "res://panel/bodies/FarHandControl.scn"
const SAMPLES := 90
const WARMUP := 30

func percentile(samples: Array[float], point: float) -> float:
	samples.sort()
	return samples[clampi(ceili(point*samples.size())-1,0,samples.size()-1)]

func capture_review(stage, label: String) -> void:
	var viewport := stage.space.get_parent() as SubViewport
	var image := viewport.get_texture().get_image()
	if image and not image.is_empty():
		image.save_jpg("user://hand-review-"+label+".jpg",.9)

func sample(lab, id: String, label: String, near: bool, pass_index: int) -> void:
	check(select_motion(lab,id),"real Motion Lab catalog selects "+id)
	var stage=lab.stage
	var actor=stage.actor
	stage.playing=false
	stage.set_physics_process(false)
	var skin := actor.rig.get_node("Skin") as MeshInstance3D
	var triangles: int = skin.mesh.surface_get_array_index_len(0)/3
	var expected := 58042 if near else 6689 if label=="control" else 11001
	check(triangles==expected,"actual skin mesh and LOD selected")
	var fingers := 0
	for i in stage.clip.get_track_count():
		var path: NodePath=stage.clip.track_get_path(i)
		if PACKER.is_finger(path.get_subname(0)) and stage.clip.track_get_type(i)==Animation.TYPE_ROTATION_3D:
			fingers+=1
	check(fingers==(30 if id=="UAL2_Chest_Open" else 0),"source finger tracks preserved")
	var panels_before: Array=actor.panel_status()
	var times: Array[float]=[]
	var native: Array[float]=[]
	var primitives: Array[float]=[]
	var draws: Array[float]=[]
	var memory := 0.
	var video_memory := 0.
	var elapsed := Time.get_ticks_usec()
	var length: float=stage.clip.length
	for i in range(WARMUP+SAMPLES):
		stage.clock=minf(length,float(i)/60.) if id=="KayJump" else fmod(float(i)/60.,length)
		var tick := Time.get_ticks_usec()
		stage.draw_pose(1./60.)
		var native_ms := (Time.get_ticks_usec()-tick)/1000.
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i>=WARMUP:
			times.append((now-elapsed)/1000.)
			native.append(native_ms)
			primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			memory=maxf(memory,Performance.get_monitor(Performance.MEMORY_STATIC))
			video_memory=maxf(video_memory,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		elapsed=now
	var panels_after: Array=actor.panel_status()
	check(verify_native(actor,near) and mini(panels_after[1]-panels_before[1],panels_after[3]-panels_before[3])>=SAMPLES,
		"native D executes both sleeves throughout the drawn sample")
	if pass_index==0:
		capture_review(stage,"%s-%s-%s" % [label,"near" if near else "far",id])
	var data := {"variant":label,"near":near,"clip":id,"pass":pass_index,"sample_count":times.size(),
		"frame_ms_p50":percentile(times,.5),"frame_ms_p95":percentile(times,.95),
		"pose_cloth_ms_p95":percentile(native,.95),"skin_triangles":triangles,
		"rendered_primitives_p50":percentile(primitives,.5),"draw_calls_p50":percentile(draws,.5),
		"static_memory_peak_bytes":memory,"video_memory_peak_bytes":video_memory,"finger_tracks":fingers,"native":panels_after}
	print("HAND_REVIEW ",JSON.stringify(data))
	stage.set_physics_process(true)

func run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Hand review requires a drawing renderer")
		quit(1)
		return
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if OS.get_name()!="Android":
		root.size=Vector2i(540,960)
	change_scene_to_file("res://motion_lab/boot.tscn")
	await scene_changed
	var lab=current_scene.lab
	await wait_layout()
	var standard := Registry.default_model()
	check(ResourceLoader.exists(CONTROL),"disposable control scene exists")
	if failed:
		quit(1)
		return
	for pass_index in 2:
		for label in (["control","review"] if pass_index==0 else ["review","control"]):
			var entry := standard.duplicate()
			if label=="control": entry.far=CONTROL
			lab.stage.load_model(entry)
			for near in [false,true]:
				lab.stage.near_view=near
				lab.stage.update_view()
				for id in ["KayJump","UAL2_Chest_Open"]:
					await sample(lab,id,label,near,pass_index)
	print("HAND_REVIEW_","FAIL " if failed else "PASS ",OS.get_name())
	quit(int(failed))
