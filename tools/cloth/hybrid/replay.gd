extends "res://tests/motion_lab.gd"
## Staged production character, shared pose sampling, and paired D/cached comparisons.
const CLIPS := ["Resting","Female1Walk","Female1Run","Female1Turn","Female1RunningJump"]
const FPS := 30

func points(values: PackedVector3Array) -> Array:
	var data := []
	for p in values: data.append([p.x,p.y,p.z])
	return data

func unpack(values: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for p in values: result.append(Vector3(p[0],p[1],p[2]))
	return result

func select(lab, id: String) -> void:
	for i in lab.visible_clips.size():
		if lab.visible_clips[i].id==id:
			lab.select_index(i)
			lab.stage.playing=false
			return
	assert(false,"Unregistered clip "+id)

func skin_state(stage) -> Dictionary:
	var sleeve = stage.actor.coat.continuous
	var torso: Transform3D = stage.actor.coat.frames[0]
	var limbs: Array = sleeve.prior_limbs
	var legs := []
	for side in ["Left","Right"]:
		var joints := PackedVector3Array()
		for part in ["UpperLeg","LowerLeg","Foot"]:
			joints.append(stage.actor.rig.get_bone_global_pose(stage.actor.rig.find_bone(side+part)).origin)
		legs.append(points(joints))
	return {"pins":points(sleeve.target),"start":points(sleeve.pos),
		"arms":[points(limbs[0]),points(limbs[1])],
		"torso":points(PackedVector3Array([torso*Vector3(0,.90,0),torso*Vector3(0,1.31,0)])),
		"hakama":points(stage.actor.tube.pos),"legs":legs}

func manifest_hash() -> String:
	return FileAccess.get_sha256("res://panel/bag.json")

func record(lab, path: String) -> void:
	var stage = lab.stage
	var surface = stage.actor.coat.continuous
	var rings := PackedInt32Array()
	for row in 8:
		for col in 24:
			var x := row*24+col
			var y := row*24+(col+1)%24
			rings.append_array(PackedInt32Array([x,y,y+24,x,y+24,x+24]))
	var result := {"schema":1,"fps":FPS,"metres":true,"basis":"Godot actor Y up +Z forward",
		"cloth_sha256":manifest_hash(),"clips":{},"rest":points(surface.rest),
		"faces":Array(surface.triangles),"pinned":[],"hakama_faces":Array(rings),
		"hakama_rest":points(stage.actor.tube.rest)}
	for i in surface.inverse_mass.size():
		if surface.inverse_mass[i]==0.: result.pinned.append(i)
	for id in CLIPS:
		select(lab,id)
		var track := []
		var total := mini(151,ceili(stage.clip.length*FPS)+31)
		for i in total:
			stage.clock=minf(float(stage.clip.length),i/float(FPS))
			stage.draw_pose(1./60.)
			stage.draw_pose(1./60.)
			track.append(skin_state(stage))
		result.clips[id]=track
		print("RECORDED ",id," ",track.size())
	var out := FileAccess.open(path,FileAccess.WRITE)
	out.store_string(JSON.stringify(result,"",true,true))

func penetration(p: Vector3, arms: Array) -> float:
	var penetration_m := 0.
	for limb in arms:
		for i in 2:
			var a: Vector3=limb[i]
			var b: Vector3=limb[i+1]
			var q := Geometry3D.get_closest_point_to_segment(p,a,b)
			var radius := .043 if i==0 else .032
			penetration_m=maxf(penetration_m,radius-p.distance_to(q))
	return penetration_m

func evaluate(lab, cache: Dictionary, output: String, movie: bool, external: bool, calm: bool, free_only: bool, terrain: bool) -> void:
	assert(cache.schema==1 and cache.fps==FPS and cache.cloth_sha256==manifest_hash())
	var stage = lab.stage
	var surface = stage.actor.coat.continuous
	var print_rows := []
	var paired := {}
	var sample_clips := CLIPS if not movie else ["Female1Turn","Female1RunningJump"]
	var modes := ["baked"] if external else (["native"] if calm else ["native","baked","hybrid"])
	if free_only:
		modes=["free"]
		sample_clips=["Female1Turn","Female1RunningJump"]
	if terrain: sample_clips=["Female1Turn"]
	for near in ([true,false] if not movie else [true]):
		stage.near_view=near
		stage.update_view()
		if movie:
			stage.camera.size=1.65
			stage.camera.position.y+=.29
			stage.camera.look_at(Vector3.UP*1.27)
		for id in sample_clips:
			if not cache.clips.has(id): continue
			for mode in modes:
				for wind in ([false] if terrain else ([false,true] if not movie else [not calm])):
					var samples: Array=cache.clips[id]
					assert(samples.size()>1)
					surface.research_baked=false
					surface.research_gain=0.
					surface.research_wind=Vector3.ZERO
					surface.research_guide.clear()
					surface.research_floor=Plane()
					select(lab,id)
					if terrain:
						surface.research_floor=Plane(Vector3(-.21,1.,0.).normalized(),.68)
					var terrain_sites := 0
					var below_terrain := 0.
					var baseline: Array=stage.actor.panel_status()
					var contacts := 0
					var peak := 0.
					var peak_edge := 0.
					var floor_gap := INF
					var pin_error := 0.
					var settled := 0.
					var usecs := []
					var wind_delta := 0.
					var against_cache := 0.
					var past := PackedVector3Array()
					var frames := 2*samples.size()-1
					for f in frames:
						var phase := f*.5
						stage.clock=minf(float(stage.clip.length),phase/FPS)
						var guide := unpack(samples[int(phase)])
						var next := unpack(samples[mini(int(phase)+1,samples.size()-1)])
						for i in guide.size(): guide[i]=guide[i].lerp(next[i],fmod(phase,1.))
						assert(guide.size()==surface.rest.size())
						surface.research_baked=mode=="baked"
						surface.research_gain=12. if mode in ["hybrid","free"] else 0.
						surface.research_free_only=mode=="free"
						surface.research_guide=guide
						surface.research_wind=Vector3(4.,0.,2.) if wind and f>15 and f<frames-35 else Vector3.ZERO
						stage.draw_pose(1./60.)
						usecs.append(surface.step_usec)
						if f==maxi(17,frames-39):
							var key := "%s-%s-%s"%[near,id,mode]
							if wind and paired.has(key):
								var zero: PackedVector3Array=paired[key]
								for i in zero.size(): wind_delta+=zero[i].distance_squared_to(surface.pos[i])
								wind_delta=sqrt(wind_delta/zero.size())
							elif not wind: paired[key]=surface.pos.duplicate()
						if mode=="baked":
							for i in guide.size(): against_cache=maxf(against_cache,guide[i].distance_to(surface.pos[i]))
						for i in surface.pos.size():
							var p:Vector3=surface.pos[i]
							assert(p.is_finite())
							if surface.inverse_mass[i]==0.:
								pin_error=maxf(pin_error,p.distance_to(surface.target[i]))
							else:
								var depth := penetration(p,surface.prior_limbs)
								contacts+=int(depth>.003)
								peak=maxf(peak,depth)
								floor_gap=minf(floor_gap,p.y)
								if terrain:
									var distance: float=surface.research_floor.distance_to(stage.actor.rig.global_transform*p)
									terrain_sites+=int(distance<-.003)
									below_terrain=maxf(below_terrain,-distance)
						for side_edges in surface.steps_by_side:
							for edge in side_edges:
								var ratio:float=surface.pos[int(edge.x)].distance_to(surface.pos[int(edge.y)])/edge.z
								peak_edge=maxf(peak_edge,ratio)
						if f==frames-32: past=surface.pos.duplicate()
						if movie and f%4==0:
							await process_frame
							RenderingServer.force_draw()
							var name := "%s-%s-%04d.jpg"%[id,mode,f]
							var viewport := stage.space.get_parent() as SubViewport
							assert(viewport.get_texture().get_image().save_jpg(output.path_join(name),.85)==OK)
					for i in past.size(): settled+=past[i].distance_squared_to(surface.pos[i])
					usecs.sort()
					var status: Array=stage.actor.panel_status()
					if mode!="baked":
						assert(status[1]>baseline[1] and status[3]>baseline[3],"native cloth must run")
					else:
						assert(status[1]==baseline[1] and status[3]==baseline[3],"playback must skip the solver")
					print_rows.append({"clip":id,"near":near,"mode":mode,"wind":wind,"frames":frames,
						"arm_samples":contacts,"arm_max_mm":peak*1000.,"floor_y_mm":floor_gap*1000.,
						"pin_max_mm":pin_error*1000.,"max_material_edge":peak_edge,
						"settled_mm":sqrt(settled/past.size())*1000.,"wind_rms_mm":wind_delta*1000.,
						"cached_vertex_max_diff_mm":against_cache*1000.,
						"terrain_samples":terrain_sites,"terrain_max_mm":below_terrain*1000.,
						"p95_ms":usecs[int(usecs.size()*.95)]*.001})
	if not movie:
		FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(print_rows,"",true,true))

func stress(lab, cache: Dictionary) -> void:
	var stage = lab.stage
	var surface = stage.actor.coat.continuous
	assert(cache.cloth_sha256==manifest_hash())
	# Start each clip through its normal selector. Carry cloth across jumps
	# within a clip and fade the reference in after every transition.
	for near in [true,false]:
		stage.near_view=near
		stage.update_view()
		for mode in ["native","hybrid"]:
			for id in ["Female1Walk","Female1Turn","Female1RunningJump","Resting"]:
				select(lab,id)
				var frames: Array=cache.clips[id]
				var before: Array=stage.actor.panel_status()
				var time := 0.
				var peaks := 0.
				var minimum := INF
				for tick in 180:
					if id=="Female1RunningJump" and tick==26:
						# Re-trigger in mid-clip without replacing any cloth history.
						time=.15
					elif id=="Female1Turn":
						time=clampf(time+(1.2 if tick<50 else -1.5)/60.,0.,stage.clip.length)
					else:
						time=minf(float(stage.clip.length),time+(1.35 if tick<70 else .72)/60.)
					stage.clock=time
					var phase := time*FPS
					var guide := unpack(frames[mini(int(phase),frames.size()-1)])
					var next := unpack(frames[mini(int(phase)+1,frames.size()-1)])
					for i in guide.size(): guide[i]=guide[i].lerp(next[i],fmod(phase,1.))
					surface.research_guide=guide
					var phase_gain := smoothstep(12.,34.,tick)
					if id=="Female1RunningJump":
						phase_gain*=smoothstep(0.,16.,absf(tick-26.))
					surface.research_gain=12.*phase_gain if mode=="hybrid" else 0.
					surface.research_wind=Vector3(4.,0.,2.) if tick>28 and tick<91 else Vector3.ZERO
					stage.draw_pose(1./60.)
					for i in surface.pos.size():
						assert(surface.pos[i].is_finite())
						minimum=minf(minimum,surface.pos[i].y)
					for edges in surface.steps_by_side:
						for edge in edges:
							var ratio: float=surface.pos[int(edge.x)].distance_to(surface.pos[int(edge.y)])/edge.z
							peaks=maxf(peaks,ratio)
				var status: Array=stage.actor.panel_status()
				assert(status[1]>before[1] and status[3]>before[3])
				print("STRESS ",near," ",mode," ",id," edge=",peaks," min_y=",minimum)

func game_test(lab, cache: Dictionary) -> void:
	assert(cache.cloth_sha256==manifest_hash())
	var guides: Array=cache.clips.Resting
	for near in [true,false]:
		if near:
			click(lab.game)
			await scene_changed
		else:
			change_scene_to_file("res://main.tscn")
			await scene_changed
		var game=current_scene
		game.set_process(false)
		await frames(18)
		var surface = game.model.coat.continuous
		game.model.update_detail(2.6 if near else 4.9)
		var hud = game.controls
		var screen: Transform2D=hud.get_global_transform_with_canvas()
		var stick: Vector2=hud.center()
		if not hud.automatic:
			touch(screen*hud.mode_button().get_center(),true,4)
			touch(screen*hud.mode_button().get_center(),false,4)
		var before: Array=game.model.panel_status()
		var forward := Vector2.ZERO
		var peak := 0.
		var previous_y := 0.
		var launches := 0
		var active := 0
		var suppressed_in_air := 0
		var turn := false
		var clock := 0.
		for tick in 535:
			if tick==15: touch(screen*(stick+Vector2.UP*46),true,1)
			if tick==102: drag(screen*(stick+Vector2.UP*69),1)
			if tick==228: drag(screen*(stick+Vector2.DOWN*69),1)
			if tick in [250,269,278]:
				touch(screen*hud.jump_center(),true,2)
				touch(screen*hud.jump_center(),false,2)
			if tick==311: touch(screen*stick,false,1)
			if tick==222: surface.research_wind=Vector3(4.,0.,2.)
			if tick==325: surface.research_wind=Vector3.ZERO
			var velocity: Vector3=game.player.velocity
			var speed := Vector2(velocity.x,velocity.z).length()
			var safe: bool=game.player.is_on_floor() and speed<.25 and (tick<14 or tick>326)
			clock=clock+1./60. if safe else 0.
			surface.research_gain=12.*smoothstep(.08,.36,clock) if safe else 0.
			surface.research_free_only=true
			surface.research_guide=unpack(guides[int(clock*FPS)%guides.size()]) if safe else PackedVector3Array()
			active+=int(surface.research_gain>0.)
			suppressed_in_air+=int(not game.player.is_on_floor() and surface.research_gain==0.)
			await physics_frame
			velocity=game.player.velocity
			var planar := Vector2(velocity.x,velocity.z)
			if tick<228 and planar.length_squared()>forward.length_squared(): forward=planar
			peak=maxf(peak,planar.length())
			turn=turn or planar.dot(forward)<-30.
			if velocity.y>3. and velocity.y-previous_y>2.: launches+=1
			previous_y=velocity.y
			for point in surface.pos: assert(point.is_finite())
		var after: Array=game.model.panel_status()
		check(game.model.close==near and after[0]=="panel-sweep-v1" and after[1]>before[1],"Game LOD and live D")
		check(turn and peak>=10.9 and launches==2 and game.player.is_on_floor(),"11 m/s reversal, two accepted jumps and recovery")
		check(active>0 and suppressed_in_air>20,"idle reference active and airborne reference suppressed")
		print("HYBRID_GAME ",near," peak=",peak," launches=",launches," guided_ticks=",active,
			" airborne_without_guide=",suppressed_in_air," native=",after)

func initialize_study(lab, cache: Dictionary, out: String) -> void:
	assert(cache.cloth_sha256==manifest_hash())
	var stage=lab.stage
	var surface=stage.actor.coat.continuous
	var take: Array=cache.clips.Resting
	var seed := unpack(take.back())
	var capture := DisplayServer.get_name()!="headless"
	for near in [true,false]:
		stage.near_view=near
		stage.update_view()
		if capture:
			stage.camera.size=1.65
			stage.camera.position.y+=.29
			stage.camera.look_at(Vector3.UP*1.27)
		var baseline := {}
		for use_seed in [false,true]:
			select(lab,"Resting")
			stage.clock=stage.clip.length
			stage.actor.coat.pos.clear()
			surface.research_initial=seed.duplicate() if use_seed else PackedVector3Array()
			surface.research_seeded=0
			var before: Array=stage.actor.panel_status()
			for tick in 151:
				surface.research_wind=Vector3(4.,0.,2.) if tick>=60 and tick<105 else Vector3.ZERO
				stage.draw_pose(1./60.)
				if tick not in [0,10,60,100,150]: continue
				var delta := 0.
				var overlap := 0.
				var initial_gap := 0.
				var edge_ratio := 0.
				for i in surface.pos.size():
					if not use_seed: continue
					delta+=surface.pos[i].distance_squared_to(baseline[tick][i])
				if not use_seed: baseline[tick]=surface.pos.duplicate()
				for i in surface.pos.size():
					var point: Vector3=surface.pos[i]
					assert(point.is_finite())
					if surface.inverse_mass[i]>0.:
						overlap=maxf(overlap,penetration(point,surface.prior_limbs))
					else:
						initial_gap=maxf(initial_gap,point.distance_to(surface.target[i]))
				for edges in surface.steps_by_side:
					for edge in edges:
						var ratio: float=surface.pos[int(edge.x)].distance_to(surface.pos[int(edge.y)])/edge.z
						edge_ratio=maxf(edge_ratio,ratio)
				print("SEED near=",near," source=",use_seed," tick=",tick," sites=",surface.research_seeded,
					" delta_mm=",sqrt(delta/surface.pos.size())*1000.," arm_mm=",overlap*1000.,
					" pin_mm=",initial_gap*1000.," longest_edge=",edge_ratio)
				if capture:
					await process_frame
					RenderingServer.force_draw()
					var viewport := stage.space.get_parent() as SubViewport
					var file := "seed-%s-%s-%03d.jpg"%[near,use_seed,tick]
					assert(viewport.get_texture().get_image().save_jpg(out.path_join(file),.89)==OK)
			var after: Array=stage.actor.panel_status()
			check(after[1]>before[1] and after[3]>before[3],"live D throughout initialization comparison")
			check(surface.research_seeded==(2 if use_seed else 0),"matched static seed consumed once")
		surface.research_wind=Vector3.ZERO

func run() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size()>=2)
	root.size=Vector2i(680,820) if args[0].begins_with("capture") or args[0]=="seed" else Vector2i(480,540)
	change_scene_to_file("res://motion_lab/boot.tscn")
	await scene_changed
	await wait_layout()
	var lab = current_scene.lab
	assert(lab.stage.actor.rig.get_bone_count()==91 and lab.stage.actor.panel_status()[0]=="panel-sweep-v1")
	if args[0]=="record": record(lab,args[1])
	else:
		var cache: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		if args[0]=="stress": stress(lab,cache)
		elif args[0]=="game": await game_test(lab,cache)
		elif args[0]=="seed": await initialize_study(lab,cache,args[2])
		else:
			var capture: bool=args[0].begins_with("capture")
			if capture: RenderingServer.render_loop_enabled=false
			await evaluate(lab,cache,args[2],capture,args[0]=="capture-external",args[0]=="capture-calm",args[0]=="free",args[0]=="terrain")
	print("HYBRID_STUDY_", "FAIL " if failed else "PASS ",args[0])
	quit(int(failed))
