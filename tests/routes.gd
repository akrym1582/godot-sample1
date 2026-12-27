extends "res://tests/movement.gd"
const Island = preload("res://island.gd")

func walk_to(goal: Vector2) -> bool:
	var body := current_scene.player as CharacterBody3D
	var stick: Vector2 = current_scene.controls.center()
	for i in 550:
		var offset := goal-Vector2(body.position.x,body.position.z)
		if offset.length() < 0.32:
			return true
		drag(stick+offset.normalized()*68,2)
		await physics_frame
	print("Blocked toward ",goal," at ",body.position)
	return false

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(4)
	var island := current_scene.island as Island
	var first := island.layout.duplicate(true)
	var manifest := FileAccess.open("res://build/layout.json",FileAccess.WRITE)
	if manifest:
		manifest.store_string(JSON.stringify(first,"  ",true,true))
		manifest.close()
	var count := island.generated.get_child_count()
	var home_id := island.get_node("Homes/Aster").get_instance_id()
	island.regenerate()
	check(first==island.layout and count==island.generated.get_child_count(),"seed and regenerated nodes")
	check(island.get_node("Homes/Aster").get_instance_id()==home_id,"preserve fixed village")
	var valid := true
	var trees := 0
	for i in first.size():
		var e: Dictionary = first[i]
		if e.id<4:
			trees += 1
		if not island.allowed(e.point) or not is_equal_approx(e.height,island.ground.sample(e.point)):
			valid = false
		for j in i:
			if e.point.distance_squared_to(first[j].point) < 23:
				valid = false
	check(valid and trees==246 and first.size()-trees==40,"spacing, height, exclusion zones and totals")
	for route in island.get_node("Trails").get_children():
		var points: PackedVector2Array = island.ground.trails[route.get_index()]
		var hud := current_scene.controls as Control
		touch(hud.center(),true,2)
		touch(hud.dash_center(),true,3)
		for p in points:
			check(await walk_to(p),str(route.name," outbound ",p))
		if route.name == "Pier":
			drag(hud.center()+Vector2.DOWN*68,2)
			await frames(30)
			check(current_scene.player.position.z < 159.51 and current_scene.player.position.y > -2,"pier end")
		points = points.duplicate()
		points.reverse()
		for p in points:
			check(await walk_to(p),str(route.name," return ",p))
		touch(hud.center(),false,2)
		touch(hud.dash_center(),false,3)
		await frames(3)
		check(current_scene.player.is_on_floor(),"back on plaza")
	var stick: Vector2 = current_scene.controls.center()
	touch(stick,true,2)
	touch(current_scene.controls.dash_center(),true,3)
	check(await walk_to(Vector2(-8,0)),"cottage path")
	drag(stick+Vector2.UP*70,2)
	await frames(90)
	var body := current_scene.player as CharacterBody3D
	check(body.position.z < -6 and body.position.z > -7.2,"cottage collision")
	current_scene.home()
	await frames(4)
	touch(stick,true,2)
	touch(current_scene.controls.dash_center(),true,3)
	for p in [Vector2(0,28),Vector2(-6,64),Vector2(0,104),Vector2(5,124),Vector2(5,141)]:
		check(await walk_to(p),"approach shallows")
	drag(stick+Vector2.DOWN*70,2)
	await frames(60)
	check(body.position.z > 141 and body.position.z<144,"deep water limit")
	touch(Vector2(current_scene.controls.size.x-100,50),true,4)
	await frames(4)
	check(body.position.length()<0.05,"return from shallows")
	quit(1 if failed else 0)
