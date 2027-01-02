extends "res://tests/cloth_transfer.gd"

const D_HASH := "86d5aed71e062b8c0a5fca7401780788aa613eba103d97715e910a6fb043a211"
const FOLD_HASH := "a108089f15777c43e21b3bf2168b96c1f20f5bdbcf104c48f1d2654f36a4dcac"
const HANDS_HASH := "d3f765a20d05a9f10bfb9b23df1741e1a1edb86f7b9d20c8cc034ca4af9cac64"

func verify_model(hero, folded: bool, near: bool) -> void:
	var panel = hero.coat.continuous
	var state: Array = hero.panel_status()
	check(hero.close==near and hero.rig.get_bone_count()==91,"actual LOD and 91-bone Traveler")
	check(panel!=null and panel.upper_fit==folded and panel.transfer_steps>0,"cage and paired display transfer")
	check(state.size()==5 and state[0]=="panel-sweep-v1" and state[2]==state[0]
		and mini(state[1],state[3])>0 and state[4]==60,"both native panels at 60 Hz")

func unload() -> void:
	var old := current_scene
	root.remove_child(old)
	old.free()
	await process_frame

func single_jump(game, near: bool) -> void:
	var hud = game.controls
	var view: Transform2D = hud.get_global_transform_with_canvas()
	var starts := 0
	var prior := 0.
	for tick in 150:
		if tick==0:
			touch(view*hud.jump_center(),true,2)
			touch(view*hud.jump_center(),false,2)
		await physics_frame
		var vy: float = game.player.velocity.y
		if vy>3. and vy-prior>2.: starts+=1
		prior=vy
	check(starts==1 and game.player.is_on_floor() and game.model.close==near,"one touch jump and stable landing")
	print("TUCK_SINGLE near=",near," impulses=",starts," native=",game.model.panel_status())

func roll(folded: bool, near: bool) -> void:
	change_scene_to_file("res://motion_lab/boot.tscn")
	await scene_changed
	var lab = current_scene.lab
	await frames(3)
	var stage = lab.stage
	stage.near_view=near
	stage.update_view()
	for i in lab.visible_clips.size():
		if lab.visible_clips[i].id=="UAL1_Roll":
			lab.select_index(i)
			break
	stage.playing=false
	stage.draw_pose(1./60.)
	stage.draw_pose(1./60.)
	verify_model(stage.actor,folded,near)
	var start: Array = stage.actor.panel_status()
	var surface = stage.actor.coat.continuous
	var end := ceili(float(stage.clip.length)*60.)
	var first := PackedVector3Array()
	var tracks := 0
	for i in stage.clip.get_track_count():
		var path := str(stage.clip.track_get_path(i))
		for digit in ["Thumb","Index","Middle","Ring","Little"]:
			if digit in path and stage.clip.track_get_type(i)==Animation.TYPE_ROTATION_3D:
				tracks+=1
				break
	check(lab.selected.id=="UAL1_Roll" and tracks==30,"Forward roll with 30 corrected finger tracks")
	for tick in range(1,end+121):
		stage.clock=minf(tick/60.,float(stage.clip.length))
		stage.draw_pose(1./60.)
		if tick==end+60: first=surface.pos.duplicate()
		# Keep the Android renderer active in the actual Lab viewport.
		if tick%10==0: await process_frame
	var done: Array = stage.actor.panel_status()
	check(mini(done[1]-start[1],done[3]-start[3])>=end+120,"native roll and two-second recovery")
	for side in 2:
		var delta := 0.
		var span: Vector2i = surface.active_range[side]
		var ring: PackedInt32Array = surface.rim_loops[side]
		var area := Vector3.ZERO
		for j in ring.size():
			area+=surface.pos[ring[j]].cross(surface.pos[ring[(j+1)%ring.size()]])*.5
		for i in range(span.x,span.y): delta+=surface.pos[i].distance_squared_to(first[i])
		var rms := sqrt(delta/(span.y-span.x))
		check(is_finite(rms) and rms<.12 and area.is_finite() and area.length()>.0001,"settled finite roll with open cuff")
		print("TUCK_ROLL near=",near," side=",side," rms_mm=",rms*1000.," area_cm2=",area.length()*10000.,
			" tracks=",tracks," native=",done)
	await unload()

func run() -> void:
	var folded := OS.get_cmdline_user_args().has("--fitted-upper-sleeve")
	var bag := FileAccess.get_sha256("res://panel/bag.json")
	print("TUCK_PACK ",OS.get_name()," folded=",folded," sha256=",bag)
	check(bag==(FOLD_HASH if folded else D_HASH),"exact research payload")
	check(FileAccess.get_sha256("res://motion_lab/ExternalMotions.res")==HANDS_HASH,"exact corrected hand library")
	for near in [true,false]:
		var lod := "near" if near else "far"
		await replay(PackedStringArray([lod,"user://tuck-"+lod,"60"]))
		verify_model(current_scene.model,folded,near)
		await single_jump(current_scene,near)
		await unload()
		await roll(folded,near)
	print("TUCK_ANDROID_FAIL" if failed else "TUCK_ANDROID_PASS")
	quit(int(failed))
