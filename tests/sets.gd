extends "res://tests/movement.gd"
const Traveler = preload("res://avatar/traveler.gd")
const BOOK = preload("res://wardrobe/catalog.tres")

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var actor := current_scene.model as Traveler
	var hud := current_scene.controls as Control
	for i in 4:
		current_scene.home()
		current_scene.arm.spring_length = 2.7
		var look := BOOK.defaults()
		for key in BOOK.models:
			look[key] = BOOK.options(key)[i%BOOK.options(key).size()]
		look.Fabric = BOOK.options("Fabric")[[0,4,5,2][i]]
		look["Hair dye"] = BOOK.options("Hair dye")[[0,2,4,5][i]]
		actor.wear(look)
		await frames(7)
		var stick: Vector2 = hud.center()
		touch(stick,true,1)
		drag(stick+Vector2.RIGHT*70,1)
		touch(hud.dash_center(),true,2)
		await frames(17)
		check(actor.motion.state=="Run" and actor.look==look,"set %d run"%i)
		check(await capture("sprint"+str(i)),"sprint pose")
		touch(hud.jump_center(),true,3)
		touch(hud.jump_center(),false,3)
		await frames(14)
		check(actor.motion.state=="Jump","set %d airborne"%i)
		check(await capture("leap"+str(i)),"jump pose")
		for part in actor.detailed:
			if part!=actor.hat:
				check(part.skin==actor.binding and part.get_node(part.skeleton)==actor.rig,"runtime skin "+part.name)
		touch(stick,false,1)
		touch(stick,false,2)
		await frames(42)
		check(actor.motion.state=="Idle","set %d grounded"%i)
	quit(1 if failed else 0)
