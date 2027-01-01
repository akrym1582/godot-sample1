extends "res://tests/underarm_probe.gd"
## Inspect the actual draw buffers and solver poses, in garment coordinates.
## Independent of backend. Binary records are little-endian float32 / int32.
func dump(path: String, data: Array) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	for buffer in data:
		var bytes: PackedByteArray=buffer.to_byte_array()
		f.store_32(bytes.size())
		f.store_buffer(bytes)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var both:=args.has("--both-lods")
	await replay(args)
	if both and not failed:
		var old:=current_scene
		root.remove_child(old)
		old.free()
		await process_frame
		args[0]="far"
		args[1]+="-far"
		await replay(args)
	if FileAccess.file_exists("res://panel/bag.json") or args.has("--native-panel"): print("PANEL_REPLAY_FAIL" if failed else "PANEL_REPLAY_PASS")
	quit(int(failed))

func replay(args: PackedStringArray) -> void:
	var near := args[0]=="near"
	var path := args[1]
	var hz := int(args[2])
	Engine.physics_ticks_per_second=hz
	var packaged := FileAccess.file_exists("res://panel/bag.json")
	var trial:=packaged or args.has("--bag-trial")
	var game=start_game(Registry.default_model() if trial else Registry.read().models[8],near)
	await frames(hz/3)
	var hud=game.controls
	var tube=game.model.tube
	var coat=game.model.coat
	var s=coat.continuous
	check(game.model.close==near and s.local_folds and s.strain_rates,"study LOD and material")
	check(s.coupled==(packaged or args.has("--coupled-sleeve")),"projection mode")
	check((s.probe!=null)==(args.has("--stock-soft") or args.has("--native-sleeve")),"solver selection")
	if s.probe:
		check(s.probe.native==args.has("--native-sleeve") and s.probe.pins.size()==28,"backend and pins")
		if not s.probe.native:
			check(s.probe.body.get_point_count()==330 and s.probe.capsules.size()==7,"live stock proxy")
	var skirt=tube.mesh.mesh.surface_get_arrays(0)
	var blouse=coat.mesh.mesh.surface_get_arrays(0)
	var bindings := PackedInt32Array()
	for entry in s.binding[args[0]]:
		bindings.append(int(entry[0]))
		bindings.append(int(entry[1]))
	check(tube.rest.size()==216 and tube.edges.size()==1128,"single ring network")
	var pocket := packaged or args.has("--pocket-sleeves")
	if args.has("--ring-sleeves") or pocket:
		check(s.triangles.size()==(1800 if pocket else 1836) and s.rest.size()==330,"two ring pocket sleeves")
		for side in 2:
			var span: Vector2i=s.active_range[side]
			var pinned:=0
			var cuff_count:=0
			for i in range(span.x,span.y):
				if s.pin_sites[i]>=0: pinned+=1
				cuff_count+=s.cuff_sites[i]
			check(pinned==9-side and cuff_count==(12 if pocket else 7) and s.opening_nodes[side].size()==6-side,"sewn root and open wrist")
	else:
		check(s.triangles.size()==1755 and s.rest.size()==330,"paired panels")
	dump(path+".mesh",[tube.rest,tube.edges,skirt[0],skirt[10],skirt[11],skirt[12],s.rest,
		s.material_points,s.triangles,s.inverse_mass,s.pin_sites,bindings,blouse[0],blouse[10],
		blouse[11],blouse[12],PackedInt32Array([s.start])])
	# push_input(..., true) expects viewport space. The HUD uses a local
	# safe frame in portrait, including on the API 35 validation device.
	var to_view:Transform2D=hud.get_global_transform_with_canvas()
	var center: Vector2=hud.center()
	if not hud.automatic:
		var mode: Vector2=hud.mode_button().get_center()
		touch(to_view*mode,true,4)
		touch(to_view*mode,false,4)
	check(s.sweep_arm==(packaged or args.has("--swept-arm")),"predicted arm contact mode")
	check(s.local_arm==(packaged or args.has("--arm-local")),"local arm prediction mode")
	check(s.native_enabled==(packaged or args.has("--native-panel")),"explicit native kernel")
	if s.native_enabled:
		check(s.panels.size()==2 and s.panels[0].get_class()=="SleevePanel","two active native material panels")
		check(s.sync_contact==(packaged or args.has("--sync-contact")) and s.fit_supports==(packaged or args.has("--fit-supports")),"native time and supports")
	var coverage
	var face_audit:=args.has("--face-audit")
	var cuff_audit:=args.has("--cuff-audit")
	var cuff_samples:=PackedVector3Array()
	var run_window := args.has("--run-coverage")
	var first_run := roundi(138.*hz/60.)
	var last_turn := roundi(238.*hz/60.)
	if args.has("--coverage") or face_audit:
		coverage=preload("res://tests/arm_coverage.gd").new(game.model,near,face_audit)
		check(not coverage.faces.is_empty() and not coverage.vertices.is_empty(),"arm coverage sample")
		if face_audit:
			dump(path+".body",[coverage.segments,coverage.skin[12],coverage.faces,s.triangles])
		else:
			dump(path+".arm",[coverage.vertices,coverage.segments,coverage.faces])
	var start_counts: Array[int]=[]
	if s.native_enabled:
		for panel in s.panels:
			start_counts.append(panel.solved_steps())
			var expected:="panel-material-v1"
			if args.has("--jolt-folds"):
				expected="panel-jph-rim-v1" if pocket and args.has("--rim-contact") else "panel-jph-dihedral-v1"
			if packaged or args.has("--face-sweep"): expected="panel-sweep-v1"
			check(panel.backend()==expected,"native solver identity")
			check(panel.supports(PackedVector3Array()).is_empty(),"reject invalid panel length")
	var previous:=Time.get_ticks_usec()
	var times:=PackedFloat32Array()
	check(hud.automatic,"Auto run engaged by the HUD")
	var fast:=Vector2.ZERO
	var reversed:=false
	var previous_y:=0.
	var launches:=0
	var air_jump:=false
	var peak:=0.
	for tick in hz*7:
		if tick==roundi(.25*hz): touch(to_view*(center+Vector2.UP*42),true,1)
		if tick==roundi(1.70*hz): drag(to_view*(center+Vector2.UP*68),1)
		if tick==roundi(3.8*hz): drag(to_view*(center+Vector2.DOWN*68),1)
		if tick in [roundi(4.17*hz),roundi(4.48*hz),roundi(4.64*hz)]:
			touch(to_view*hud.jump_center(),true,2)
			touch(to_view*hud.jump_center(),false,2)
		if tick==roundi(5.18*hz): touch(to_view*center,false,1)
		if args.has("--trace-309") and hz==90:
			s.audit=trace.bind(s) if tick==309 else Callable()
		await physics_frame
		if cuff_audit:
			for side in 2:
				cuff_samples.append(Vector3(tick,side,s.rim_loops[side].size()))
				cuff_samples.append_array(s.prior_limbs[side])
				for node in s.rim_loops[side]:
					cuff_samples.append(s.pos[node])
		var velocity:Vector3=game.player.velocity
		var planar:=Vector2(velocity.x,velocity.z)
		if tick<roundi(3.8*hz) and planar.length_squared()>fast.length_squared(): fast=planar
		if fast.dot(planar)<-30.: reversed=true
		if velocity.y>3. and velocity.y-previous_y>2.: launches+=1
		previous_y=velocity.y
		air_jump=air_jump or game.stride.air_used
		var regular_sample := hz==60 and (tick in [0,77,156,255,316,323,419] or (tick>=218 and tick<=238))
		if face_audit:
			var phase:=roundi(tick*60./hz)
			if (phase>=220 and phase<=235) or tick in [roundi(165.*hz/60.),roundi(255.*hz/60.),roundi(323.*hz/60.)]:
				var draw:Array=coverage.sample(game.model)
				dump(path+".face"+str(tick),[draw[0],draw[2],s.pos])
		elif coverage and (regular_sample or (run_window and tick>=first_run and tick<=last_turn)):
			dump(path+".arm"+str(tick),coverage.sample(game.model))
		var now:=Time.get_ticks_usec()
		times.append_array(PackedFloat32Array([tick,s.step_usec,now-previous,tube.draft]))
		previous=now
		if tick in [0,14,77,156,227,228,229,230,231,232,233,254,255,256,316,323,380,419] and hz==60:
			dump(path+"."+str(tick),[tube.pos,s.pos])
		for links in s.steps_by_side:
			for link in links:
				peak=maxf(peak,s.pos[int(link.x)].distance_to(s.pos[int(link.y)])/link.z)
	if packaged or args.has("--face-sweep"):
		for side in 2:
			check(s.prior_limbs[side].size()==7 and s.rim_loops[side].size()==12,"moving hand envelope, open twelve-site cuff")
	if packaged or args.has("--surface-fit"):
		check(pocket and s.rebound_pairs==5 and s.transfer_steps>=hz*7,"fitted both sleeve surfaces every step")
		for panel in s.panels:
			check(panel.transfer(s.pos,PackedVector3Array()).is_empty(),"reject invalid transfer input")
			var shift := Vector3(.3,-.9,.11)
			var rot := Basis(Vector3(3,4,1).normalized(),1.7)
			var rigid := PackedVector3Array()
			for point in s.fitted_bind: rigid.append(rot*point+shift)
			var cols: PackedVector3Array = panel.transfer(rigid,s.fitted_bind)
			var error := 0.
			for j in cols.size(): error=maxf(error,cols[j].distance_to(rot[j%3]))
			check(cols.size()==495 and error<.001,"fitted rotation reproduces rigid motion")
	dump(path+".time",[times])
	if cuff_audit:
		dump(path+".cuff",[cuff_samples])
	var stopped:bool=game.player.is_on_floor() and game.player.velocity.length()<.05
	print("PANEL_MOTION peak ",fast.length()," reversed ",reversed," launches ",launches," air ",air_jump," landed_stopped ",stopped)
	check(fast.length()>=10.99 and reversed,"actual full sprint and reversal")
	check(launches==2 and air_jump and stopped,"two impulses, no third and grounded stop")
	if s.native_enabled:
		for side in 2:
			var kernel=s.panels[side]
			var completed:int=kernel.solved_steps()-start_counts[side]
			if packaged: check(kernel.backend()=="panel-sweep-v1","packaged native backend")
			print("NATIVE ",kernel.backend()," side ",side," steps ",completed)
			check(completed>=hz*7-1,"native substeps during touch replay")
		check(s.pos.size()==330 and s.previous.size()==330,"native state lengths")
		var finite:=true
		for i in s.pos.size():
			finite=finite and s.pos[i].is_finite() and s.previous[i].is_finite()
		check(finite,"finite native material and history")
		if s.fit_supports:
			print("SUPPORT max residual mm ",s.support_error*1000.," -> ",s.adjusted_error*1000.," max shift mm ",s.support_shift*1000.)
			check(s.adjusted_error<s.support_error and s.adjusted_error<.001 and s.support_shift<.03,"paired support mismatch reduced")
	if s.probe: check(s.probe.pin_error<.0001,"pin accuracy")
	check(game.model.close==near,"LOD held")
	check(peak<3.,"peak strain %.3f" % peak)
	if trial:
		var costs:=PackedFloat32Array()
		for i in range(1,times.size(),4): costs.append(times[i])
		costs.sort()
		print("BAG_LOD ",args[0]," p95_us ",costs[int(costs.size()*.95)]," peak ",peak," panel ",game.model.panel_status())
		await recover_bag(game,s,hud,to_view,center)

func recover_bag(game,s,hud,to_view: Transform2D,center: Vector2) -> void:
	# Keep the live simulation and its history through two more round trips.
	# Return to the same heading, then sample the idle pose in belt coordinates.
	var reference: PackedVector3Array
	var normals: Array[Vector3]=[]
	for cycle in 3:
		if cycle:
			touch(to_view*(center+Vector2.UP*68),true,1)
			for tick in 126:
				if tick==53: drag(to_view*(center+Vector2.DOWN*68),1)
				if tick in [65,83]:
					touch(to_view*hud.jump_center(),true,2)
					touch(to_view*hud.jump_center(),false,2)
				if tick==100: touch(to_view*center,false,1)
				await physics_frame
				if tick in [67,85]: check(game.player.velocity.y>3.,"recovery jump impulse")
		for tick in 120: await physics_frame
		check(game.player.is_on_floor() and game.player.velocity.length()<.05,"restored stationary player")
		if cycle==0: reference=s.pos.duplicate()
		for side in 2:
			var span: Vector2i=s.active_range[side]
			var error:=0.
			var strain:=0.
			var drop:=0.
			var hem:=0
			var up: Vector3=game.model.coat.prev.basis.inverse()*Vector3.UP
			for i in range(span.x,span.y):
				error+=s.pos[i].distance_squared_to(reference[i])
				if s.rest[i].y<.68:
					drop+=(s.pos[s.anchors[i]]-s.pos[i]).dot(up)
					hem+=1
			var area:=Vector3.ZERO
			var ring: PackedInt32Array=s.rim_loops[side]
			for j in ring.size():
				area+=s.pos[ring[j]].cross(s.pos[ring[(j+1)%ring.size()]])*.5
			for link in s.steps_by_side[side]:
				strain=maxf(strain,s.pos[int(link.x)].distance_to(s.pos[int(link.y)])/link.z)
			if cycle==0: normals.append(area.normalized())
			var rms:=sqrt(error/(span.y-span.x))
			print("BAG_REST ",cycle," side ",side," rms_mm ",rms*1000.," drop_mm ",drop*1000./maxi(1,hem)," area_cm2 ",area*10000.," strain ",strain)
			check(is_finite(rms) and drop>0. and area.length()>.0001 and strain<3.,"hanging finite panel with open cuff")
			check(area.dot(normals[side])>0. and rms<.12 and strain<1.6,"no persistent inversion or runaway stretch")

# Replay the same input at the previously observed overshoot, including
# the original ordering. No trajectory feedback from the shadow solve.
func trace(stage: String, s) -> void:
	var extension:=0.
	var residual:=0.
	var gap:=0.
	for edge in s.extension_limits[0]:
		extension=maxf(extension,s.pos[int(edge.x)].distance_to(s.pos[int(edge.y)])-edge.z)
	for i in 165:
		if s.inverse_mass[i]==0.: continue
		residual=maxf(residual,s.pos[i].distance_to(s.pos[s.anchors[i]])-s.reach[i])
		gap=maxf(gap,s.plane_offset[i]-s.pos[i].dot(s.contact_normals[i]))
	print("PATCH ",stage," mm ",s.pos[24].distance_to(s.pos[143])*1000.," max edge/reach/plane ",
		Vector3(extension,residual,gap)*1000.," p24 ",s.pos[24]*1000.," p143 ",s.pos[143]*1000.)
