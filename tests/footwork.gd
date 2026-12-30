extends "res://tests/secondary.gd"

# One continuous northbound pass along the plaza road, then a reversal.
# Input is camera-relative. The observation camera never drives the stick.
var eye: Camera3D
var slope := false

func track() -> void:
	var focus := current_scene.player.position as Vector3
	focus.y = .92+(focus.y if slope else maxf(0.,focus.y*.68))
	eye.position = focus+Vector3(3.15,-.22,0)
	eye.look_at(focus)

func steer(i: int, hud: Control, origin: Vector2) -> void:
	match i:
		3: touch(origin+Vector2.UP*27,true,1)
		32: drag(origin+Vector2.UP*45,1)
		56: drag(origin+Vector2.UP*65,1)
		78: touch(hud.dash_center(),true,2)
		112: touch(hud.dash_center(),false,2)
		119: drag(origin+Vector2.DOWN*65,1)
		140: touch(hud.jump_center(),true,3)
		142: touch(hud.jump_center(),false,3)
		169: touch(origin,false,1)

func run() -> void:
	if DisplayServer.get_name()=="headless":
		for rate in [30,60,90]:
			await verify(rate)
		quit(1 if failed else 0)
		return
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(12)
	actor = current_scene.model
	current_scene.change_distance(-200)
	var hud: Control = current_scene.controls
	var origin: Vector2 = hud.center()
	eye = Camera3D.new()
	current_scene.add_child(eye)
	eye.fov = 43.
	eye.current = true
	RenderingServer.frame_pre_draw.connect(track)
	slope = "--slope" in OS.get_cmdline_user_args()
	if slope:
		await hill_start(60)
	var folder := "res://build/slope" if slope else "res://build/footwork"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in (90 if slope else 188):
		if slope:
			hill_input(i,origin)
		else:
			steer(i,hud,origin)
		await RenderingServer.frame_post_draw
		if i%10==0:
			print("frame ",i," ",current_scene.player.position)
		if root.get_texture().get_image().save_png(folder+"/%04d.png"%i)!=OK:
			quit(1)
			return
	RenderingServer.frame_pre_draw.disconnect(track)
	quit()

func joint(key: String) -> Transform3D:
	return actor.rig.get_bone_global_pose(actor.rig.find_bone(key))

func hill_start(rate: int) -> float:
	current_scene.home()
	var y: float = current_scene.island.ground.sample(Vector2(0,-60))
	current_scene.player.position = Vector3(0,y+.08,-60)
	await frames(rate)
	return y

func hill_input(i: int, origin: Vector2) -> void:
	match i:
		0: touch(origin+Vector2.UP*65,true,1)
		45: drag(origin+Vector2.DOWN*65,1)

func verify(rate: int) -> void:
	Engine.physics_ticks_per_second = rate
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(12)
	actor = current_scene.model
	var hud: Control = current_scene.controls
	var origin: Vector2 = hud.center()
	var player: CharacterBody3D = current_scene.player
	cache_boots()
	var tips := edges()
	var strikes := 0
	var stride_ticks := int(rate/30.)
	var peak := -INF
	var lean := 0.
	var ankle := Vector2(INF,-INF)
	var prior := joint("FootL").origin
	var fastest := 0.
	var gap := Vector2(INF,-INF)
	var distances := []
	var highest := 0.
	var low := 1.
	for tick in 188*stride_ticks:
		var i := floori(float(tick)/stride_ticks)
		if tick%stride_ticks==0:
			steer(i,hud,origin)
		await physics_frame
		if not clearance(tips):
			strikes += 1
		var foot := joint("FootL").origin
		fastest = maxf(fastest,foot.distance_to(prior)*rate)
		prior = foot
		if i in [31,55,77,111,168] and (tick+1)%stride_ticks==0:
			distances.append(-player.position.z)
		if i>=86 and i<112:
			var thigh := joint("KneeL").origin-joint("ThighL").origin
			peak = maxf(peak,rad_to_deg(atan2(thigh.z,-thigh.y)))
			lean += rad_to_deg(joint("Spine").basis.get_euler().x)/(26*stride_ticks)
			ankle = Vector2(minf(ankle.x,foot.z),maxf(ankle.y,foot.z))
		if player.is_on_floor() and actor.motion.run==0.:
			var h := heights()
			var bottom := minf(h.x,h.y)
			gap = Vector2(minf(gap.x,bottom),maxf(gap.y,bottom))
		highest = maxf(highest,player.position.y)
		if i>=160 and player.is_on_floor():
			low = minf(low,joint("Pelvis").origin.y)
	print("Pass ",rate," Hz m ",distances," thigh ",peak," lean ",lean," ankle ",ankle," peak m/s ",fastest," gap ",gap," strikes ",strikes," landing ",low)
	check(peak>35 and peak<65 and lean>14 and -ankle.x>ankle.y,"trailing recovery under inclined trunk")
	check(fastest<16 and gap.x>-.006 and gap.y<.009,"continuous swing and walk support")
	check(highest>1. and low<.93 and player.is_on_floor(),"launch, absorb and settle")
	check(strikes==0,"cloth at launch, reversal and landing")
	var speeds := [0.73,1.42,2.15,8.]
	var start := 0.
	for j in 4:
		var seconds: float = [29.,24.,22.,34.][j]/30.
		check(absf(distances[j]-start-speeds[j]*seconds)<.02,"stick speed "+str(speeds[j]))
		start = distances[j]
	check(distances[4]<distances[3]-2.,"reverse direction")
	var y := await hill_start(rate)
	for i in 3*rate:
		if i==45*stride_ticks:
			check(player.position.y>y+.5,"climbed incline")
		if i%stride_ticks==0:
			hill_input(floori(float(i)/stride_ticks),origin)
		await physics_frame
		if not clearance(tips):
			strikes += 1
		var h := heights()
		var bottom := minf(h.x,h.y)
		gap = Vector2(minf(gap.x,bottom),maxf(gap.y,bottom))
	touch(origin,false,1)
	print("Including slope ",rate," Hz gap ",gap," strikes ",strikes)
	check(gap.x>-.006 and gap.y<.009 and strikes==0,"slope support and cloth clearance")
