extends "res://tests/smoke_test.gd"

func drag(p: Vector2, id: int) -> void:
	var e := InputEventScreenDrag.new()
	e.position = p
	e.index = id
	root.push_input(e,true)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

var failed := false
func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)
	else:
		print("PASS ",label)

func cancel_touch(p: Vector2, id: int) -> void:
	var e := InputEventScreenTouch.new()
	e.position = p
	e.index = id
	e.canceled = true
	root.push_input(e,true)

func jump_sequences(hud: Control) -> void:
	var p: Vector2 = hud.jump_center()
	for buffered in [false,true]:
		for owner_cancel in [false,true]:
			touch(p,true,4)
			if buffered:
				hud.take_jump(.016,false)
			touch(p,true,5)
			cancel_touch(p,4 if owner_cancel else 5)
			touch(p,false,5 if owner_cancel else 4)
			check(hud.take_jump(.016,true)!=owner_cancel,"jump owner cancel=%s buffered=%s" % [owner_cancel,buffered])
			check(not hud.take_jump(.016,true),"no duplicate action")
	touch(p,true,4)
	check(hud.take_jump(.016,true),"initial jump")
	touch(p,true,5)
	check(not hud.take_jump(.016,true),"second finger cannot retrigger held jump")
	touch(p,false,4)
	touch(p,false,5)
	touch(p,true,4)
	touch(p,false,4)
	hud.take_jump(.016,false)
	touch(p,true,4)
	cancel_touch(p,4)
	check(hud.take_jump(.016,true),"completed tap survives canceled second contact")
	touch(p,true,4)
	hud.take_jump(.1,false)
	touch(p,true,5)
	touch(p,false,4)
	touch(p,false,5)
	hud.take_jump(.025,false)
	check(not hud.take_jump(.016,true),"second finger and release do not extend buffer")
	touch(p,true,4)
	touch(p,true,5)
	hud.notification(NOTIFICATION_APPLICATION_PAUSED)
	check(hud.jump_id==-1 and not hud.take_jump(.016,true),"pause clears jump owner and pending action")
	touch(hud.center()+Vector2.RIGHT*60,true,1)
	touch(hud.dash_center(),true,2)
	touch(hud.size*Vector2(.68,.4),true,3)
	touch(p,true,4)
	touch(p,true,5)
	hud.take_jump(.016,false)
	cancel_touch(p,4)
	cancel_touch(p,5)
	check(not hud.take_jump(.016,true) and hud.stick_id==1 and hud.dash_id==2 and hud.fingers.keys()==[3],"cancel preserves movement and orbit")
	hud.clear()

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(4)
	var hud := current_scene.controls as Control
	var body := current_scene.player as CharacterBody3D
	var arm := current_scene.arm as SpringArm3D
	jump_sequences(hud)
	# A canceled Android pointer must not fire a queued jump on landing.
	for buffered in [false,true]:
		touch(hud.jump_center(),true,4)
		if buffered:
			hud.take_jump(.016,false)
		cancel_touch(hud.jump_center(),4)
		check(not hud.take_jump(.016,true),"cancel jump buffered=%s" % buffered)
	var stick: Vector2 = hud.center()
	var view := hud.size*Vector2(0.68,0.4)
	var home := Vector2(hud.size.x-100,50)
	touch(stick,true,3)
	drag(stick+Vector2.UP*70,3)
	await frames(12)
	check(body.position.z < -.36 and absf(body.velocity.z+2.15)<.01,"walk")
	touch(hud.dash_center(),true,6)
	touch(view,true,1)
	drag(view+Vector2(70,30),1)
	await frames(3)
	check(body.velocity.length() > 7 and arm.rotation.y < -0.3,"dash and orbit")
	touch(view+Vector2.RIGHT*150,true,2)
	drag(view+Vector2.RIGHT*240,2)
	check(arm.spring_length < 4.55,"pinch")
	touch(view,false,1)
	touch(view,false,2)
	touch(view,false,6)
	await frames(2)
	check(hud.stick_id == 3 and hud.dash_id == -1 and hud.fingers.is_empty(),"independent releases")
	touch(hud.jump_center(),true,4)
	touch(hud.jump_center(),false,4)
	await frames(8)
	check(body.position.y > 0.5 and not body.is_on_floor(),"jump")
	touch(view,false,3)
	await frames(55)
	check(body.is_on_floor() and body.velocity.length() < 0.1,"land and stop")
	# Drag jitter from a resting thumb should not move the camera.
	var angle := arm.rotation
	touch(view,true,5)
	drag(view+Vector2(2,1),5)
	check(arm.rotation==angle,"touch slop")
	drag(view+Vector2(7,1),5)
	check(arm.rotation!=angle,"slow accumulated orbit")
	touch(view,false,5)
	arm.rotation = angle
	touch(stick+Vector2.RIGHT*9,true,7)
	check(hud.stick.length()>0 and hud.stick.length()<.025,"gentle start outside dead zone")
	touch(stick,false,7)
	# Tap just before landing during an actual jump.
	touch(hud.jump_center(),true,4)
	touch(hud.jump_center(),false,4)
	await frames(41)
	check(not body.is_on_floor() and body.velocity.y<0,"descending")
	touch(hud.jump_center(),true,4)
	touch(hud.jump_center(),false,4)
	await frames(9)
	check(body.velocity.y>0 and body.position.y>.25,"landing consumes early tap")
	touch(hud.jump_center(),true,4)
	touch(hud.jump_center(),false,4)
	await frames(46)
	check(body.is_on_floor(),"expired input never repeats")
	for what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,Control.NOTIFICATION_RESIZED]:
		touch(stick+Vector2.UP*70,true,7)
		touch(view,true,8)
		touch(hud.dash_center(),true,9)
		touch(hud.jump_center(),true,4)
		touch(hud.jump_center(),false,4)
		hud.take_jump(.016,false)
		hud.notification(what)
		check(not hud.take_jump(.016,true),"clear pending jump %s" % what)
		drag(view,7)
		check(hud.stick.is_zero_approx() and hud.fingers.is_empty() and hud.dash_id < 0,"clear inputs %s" % what)
	touch(home,true)
	touch(home,false)
	await frames(3)
	check(body.position.length() < 0.03,"return to plaza")
	touch(stick+Vector2.UP*70,true,3)
	touch(hud.dash_center(),true,4)
	await frames(340)
	check(body.position.y > 1.9 and body.is_on_floor(),"climb north hill")
	touch(home,true)
	touch(home,false)
	touch(stick+Vector2(55,-55),true,3)
	await frames(165)
	check(body.position.x > 3 and body.position.x < 3.5 and body.position.z > -3.5,"tree collision")
	touch(home,true)
	touch(home,false)
	await frames(3)
	check(body.position.length() < 0.03 and hud.stick_id == -1,"reset while moving")
	current_scene.change_distance(100)
	touch(view,true,5)
	drag(view+Vector2(392.7,0),5)
	touch(view,false,5)
	await frames(5)
	check(arm.get_hit_length() < arm.spring_length,"camera at tree")
	touch(stick+Vector2.UP*64,true,3)
	root.size = Vector2i(540,960)
	if DisplayServer.get_name()=="headless":
		current_scene.ui.place(Rect2(0,0,540,960))
	await frames(5)
	check(hud.stick_id == -1,"resize clears stick")
	quit(1 if failed else 0)
