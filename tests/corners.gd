extends "res://tests/secondary.gd"

# One case per combination. Mirrored half-turns approach PI from each side
# so the controller's wrap at exactly PI never chooses both turns for us.
var movie := false
var close := false
var study := false
var trace := false
var folder := ""
var n := 0
var eye: Camera3D
var tips: Array
var hud: Control
var origin: Vector2
var groups := {}

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(12)
	actor = current_scene.model
	hud = current_scene.controls as Control
	origin = hud.center()
	movie = DisplayServer.get_name()!="headless"
	close = "--near" in OS.get_cmdline_user_args()
	folder = "res://build/"+("near" if close else "normal")
	study = movie and "--study" in OS.get_cmdline_user_args()
	if study: folder = "res://build/study"
	trace = "--trace" in OS.get_cmdline_user_args()
	tips = edges()
	if movie:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
		if close:
			eye = Camera3D.new()
			current_scene.add_child(eye)
			eye.fov = 44.
			eye.current = true
	else:
		cache_boots()
	for mode in 3:
		for side in 2:
			for angle in [90,180]:
				for sign_x in [-1,1]:
					if movie and [mode,side,angle,sign_x] not in [
						[0,0,90,-1],[0,0,90,1],[0,1,180,1],[0,1,180,-1],
						[1,0,90,1],[1,1,180,-1],[2,0,180,1],[2,1,90,-1]]:
						continue
					await corner(mode,side,angle,sign_x)
	for key: Vector2i in groups:
		var data: Array = groups[key]
		data.sort()
		var p95: float = data[int(.95*data.size())]
		var limits := Vector2(25.,80.) if key.x!=1 else Vector2(160.,195.)
		print("Corner ",key," samples ",data.size()," p95 ",p95," max ",data[-1])
		check(p95<limits[int(key.y==180)],"bounded persistent slip "+str(key))
	quit(1 if failed else 0)

# Mode 0 walk, 1 dash, 2 release and restart after six ticks.
# The lead-in ends on left or right support at unchanged controller speed.
func corner(mode: int, side: int, angle: int, sign_x: int) -> void:
	current_scene.home()
	current_scene.player.position.z += 6.
	if close:
		current_scene.change_distance(-200)
	await frames(36)
	var start := (44+12*side) if mode==1 else (34+18*side)
	var label := "%d %d %d %d"%[mode,side,angle,sign_x]
	var d := Vector2(sign_x,.0) if angle==90 else Vector2(.001*sign_x,1.).normalized()
	var group := Vector2i(mode,angle)
	var window := []
	var bad := 0
	var max_step := 0.
	var sep := INF
	var count := 0
	var at_turn := Vector3.ZERO
	var last := {}
	var left := actor.rig.find_bone("FootL")
	var right := actor.rig.find_bone("FootR")
	var kl := actor.rig.find_bone("KneeL")
	var kr := actor.rig.find_bone("KneeR")
	for t in range(-start,42):
		if t==-start:
			touch(origin+Vector2.UP*65,true,1)
			if mode==1: touch(hud.dash_center(),true,2)
		if t==0:
			at_turn = current_scene.player.position
			if mode==2: touch(origin,false,1)
			else: drag(origin+d*65,1)
		if mode==2 and t==6: touch(origin+d*65,true,1)
		await physics_frame
		if movie:
			if close:
				var aim: Vector3 = current_scene.player.position+Vector3.UP*.91
				eye.position = aim+Vector3(-sign_x*1.8,.18,2.55)
				if study and angle==180 and side==1 and mode==0:
					aim.y += .09
					eye.position = aim+Vector3(-sign_x*1.55,.18,.91)
				if study and mode==2:
					aim.y -= .39
					eye.position = aim+Vector3(-sign_x*1.6,.32,1.16)
				eye.look_at(aim)
			if t>=(-23 if study else -7) and t%2!=0:
				if study: print("FRAME ",n," ",current_scene.player.position)
				RenderingServer.force_draw(false,1./30.)
				if root.get_texture().get_image().save_png(folder+"/%04d.png"%n)!=OK:
					quit(1)
					return
				n+=1
			continue
		if t< -3: continue
		# Four consecutive frames within 4 mm of terrain, middle pair only.
		var h := heights(true)
		if t==-1:
			print("LOAD ",label," ",h," ",actor.motion.phase)
			check((h.x<h.y)==(side==1) and minf(h.x,h.y)<.004,"loaded foot "+label)
		for j in [left,right]:
			var f := actor.rig.get_bone_global_pose(j).origin
			if j in last: max_step = maxf(max_step,f.distance_to(last[j]))
			last[j] = f
		sep = minf(sep,actor.rig.get_bone_global_pose(kl).origin.distance_to(actor.rig.get_bone_global_pose(kr).origin))
		if not clearance(tips) or minf(h.x,h.y)<-.006 or (mode!=1 and minf(h.x,h.y)>.009):
			bad+=1
		window.append(previous)
		if window.size()==4:
			for i in window[2]:
				if i in window[1] and i in window[3] and i in window[0]:
					var mm: float = window[2][i].distance_to(window[1][i])*1000.
					if not groups.has(group): groups[group] = []
					groups[group].append(mm)
					if trace: print("PATCH ",label," ",t-1," ",mm)
					count+=1
			window.pop_front()
		if trace and t>=0 and t<24:
			for k in ["L","R"]:
				var pos: Vector4 = actor.motion.last_steps[k]
				if pos.y<.101 and actor.motion.plants[k].held:
					print("PLANT ",label," ",t," ",k," ",pos.x," ",pos.z)
	print("END ",label," ",current_scene.player.position)
	if not movie:
		var travel: Vector3 = current_scene.player.position-at_turn
		var distance := (8. if mode==1 else 2.15)*(36. if mode==2 else 42.)/60.
		check(Vector2(travel.x,travel.z).distance_to(d*distance)<.01,"commanded travel "+label)
		check(count>=(70 if mode==1 else 480),"persistent contact samples "+label)
		check(bad==0 and max_step<.23 and sep>.12,"support, sleeves and knee separation "+label)
		print("CASE ",label," ",count," ",bad," ",max_step," ",sep," ",current_scene.player.position)
	touch(origin,false,1)
	if mode==1: touch(hud.dash_center(),false,2)
