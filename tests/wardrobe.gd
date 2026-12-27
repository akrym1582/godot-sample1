extends "res://tests/movement.gd"
const Editor = preload("res://wardrobe/editor.gd")
const BOOK = Editor.BOOK
var panel: Editor
var open: Vector2
var render: bool

func tap(pos: Vector2) -> void:
	touch(pos,true,7)
	touch(pos,false,7)

func press(key: String) -> void:
	tap(panel.get_global_transform_with_canvas()*panel.boxes[key].get_center())

func snap(stem: String) -> void:
	if render:
		await frames(3)
		check(await capture(stem),stem)

func run() -> void:
	if not "--wardrobe-test" in OS.get_cmdline_user_args():
		quit(1)
		return
	render = DisplayServer.get_name()!="headless"
	var path := "user://test-wardrobe.json"
	if not "--reload" in OS.get_cmdline_user_args():
		DirAccess.remove_absolute(path)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(7)
	panel = current_scene.editor
	if panel.path!=path:
		quit(1)
		return
	var actor := current_scene.model as Editor.Studio.Traveler
	if "--reload" in OS.get_cmdline_user_args():
		check(actor.look.Hair=="Long" and actor.look.Jacket=="Guard" and actor.look.Pin=="Crescent","cold start restore")
		DirAccess.remove_absolute(path)
		quit(1 if failed else 0)
		return
	var hud := current_scene.controls as Control
	open = Vector2(hud.size.x-273,50)
	var initial := actor.look.duplicate()
	check(initial==BOOK.defaults(),"initial look")
	var position_before: Vector3 = current_scene.player.position
	var camera_before: Vector3 = current_scene.arm.rotation
	touch(hud.center()+Vector2.UP*60,true,1)
	tap(open)
	check(panel.visible and not hud.visible and hud.stick_id==-1,"enter wardrobe clears stick")
	await frames(4)
	press("1")
	check(panel.studio.actor.look.Hair=="Bob" and actor.look==initial,"preview isolated")
	var center := panel.preview.get_center()
	touch(center,true,2)
	drag(center+Vector2.RIGHT*60,2)
	check(panel.studio.actor.rotation.y>0,"turn")
	touch(center-Vector2.RIGHT*40,true,3)
	drag(center-Vector2.RIGHT*130,3)
	check(panel.studio.zoom>1.6,"pinch")
	touch(center,false,2)
	touch(center,false,3)
	touch(hud.center(),false,1)
	press("Cancel")
	check(actor.look==initial and hud.visible and not FileAccess.file_exists(path),"cancel")
	check(current_scene.player.position==position_before and current_scene.arm.rotation==camera_before,"frozen gameplay")
	tap(open)
	await snap("wardrobe")
	var preview := panel.studio.actor
	var groups := {"Hair":"Hair","Jacket":"Tunic","Bottom":"Trousers","Shoes":"Boots","Pin":"Hat"}
	for slot: String in groups:
		press(slot)
		var forms := []
		for i in BOOK.options(slot).size():
			press(str(i))
			var instance := preview.hat if slot=="Pin" else preview.get_node(groups[slot]) as MeshInstance3D
			if slot!="Pin":
				check(instance.skin==preview.binding and instance.get_node(instance.skeleton)==preview.rig,"bind "+slot)
			var points: PackedVector3Array = instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if instance.mesh else PackedVector3Array()
			check(not points in forms,"unique geometry "+slot)
			forms.append(points)
			check(preview.look[slot]==BOOK.options(slot)[i],"slot "+slot)
	for slot: String in BOOK.palettes:
		press(slot)
		for i in BOOK.options(slot).size():
			press(str(i))
			check(preview.look[slot]==BOOK.options(slot)[i],"palette "+slot)
	press("Reset")
	check(preview.look==initial,"reset preview")
	for i in 4:
		for slot: String in groups:
			press(slot)
			press(str(i%BOOK.options(slot).size()))
		press("Hair dye")
		press(str([0,2,4,5][i]))
		press("Fabric")
		press(str([0,4,5,2][i]))
		press("Jacket")
		await snap("set"+str(i))
		press("Eyes")
		await snap("face"+str(i))
	press("Pin")
	press("1")
	var expected := panel.draft.duplicate()
	press("Apply")
	check(actor.look==expected and BOOK.restore(path)==expected and hud.visible,"apply and reload")
	tap(open)
	press("Reset")
	press("Cancel")
	check(actor.look==expected and BOOK.restore(path)==expected,"cancel after apply")
	await snap("play4")
	if render:
		root.size = Vector2i(540,960)
		await frames(5)
		await snap("portrait-play")
		tap(hud.get_global_transform_with_canvas()*Vector2(hud.size.x-273,50))
		press("Fabric")
		await snap("portrait-editor")
		press("Cancel")
	quit(1 if failed else 0)
