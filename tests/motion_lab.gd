extends "res://tests/movement.gd"

func click(button: Control) -> void:
	var point := button.get_global_rect().get_center()
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event,true)

func wait_layout() -> void:
	for i in 4:
		await process_frame

func sample_boots(actor) -> Dictionary:
	var mesh: MeshInstance3D = actor.meshes[0]
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var boots := PackedInt32Array()
	for i in vertices.size():
		if vertices[i].y<.035:
			boots.append(i)
	return {"boots":boots,"vertices":vertices,"joints":joints,"weights":weights,"skin":mesh.skin}

func boot_height(actor,data: Dictionary) -> float:
	var skin: Skin = data.skin
	var poses: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var id: int = actor.rig.find_bone(skin.get_bind_name(i))
		poses.append(actor.transform*actor.rig.get_bone_global_pose(id)*skin.get_bind_pose(i))
	var minimum := INF
	for i: int in data.boots:
		var point := Vector3.ZERO
		for k in range(i*8,i*8+8):
			point += data.weights[k]*(poses[data.joints[k]]*data.vertices[i])
		minimum = minf(minimum,point.y+.018)
	return minimum

func run() -> void:
	root.size = Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab = current_scene.lab
	await wait_layout()
	check(lab.stage.actor.rig.get_bone_count()==91 and lab.selected.id=="Female1Walk","Motion Lab is the default app")
	click(lab.next)
	await frames(8)
	check(lab.selected.id=="KayJump" and lab.stage.clock>0.,"real player selects KayKit through Next")
	click(lab.source_text)
	await wait_layout()
	var details := lab.find_child("*AcceptDialog*",true,false) as AcceptDialog
	check(details!=null and "CC0" in details.dialog_text and "Knight.glb" in details.dialog_text,"source shows license and input")
	if details: details.confirmed.emit()
	await wait_layout()
	click(lab.play)
	var paused: float = lab.stage.clock
	await frames(5)
	check(lab.stage.clock==paused,"paused comparison pose holds")
	click(lab.next)
	await frames(5)
	check(lab.selected.id=="UALWalk" and lab.stage.clock>0.,"loads Quaternius through Next")
	click(lab.compare)
	await wait_layout()
	check(lab.reference.id=="Walk" and lab.stage.clock>0.,"authored comparison on the matching phase")
	click(lab.compare)
	click(lab.camera_angles)
	click(lab.lod)
	await wait_layout()
	check(lab.reference.is_empty() and lab.stage.angle==1 and not lab.stage.actor.close,"camera and distance switch")
	click(lab.loop)
	lab.stage.clock = lab.stage.clip.length-.01
	await frames(4)
	check(not lab.stage.playing and is_equal_approx(lab.stage.clock,lab.stage.clip.length),"one-shot playback ends")
	click(lab.loop)
	click(lab.play)
	lab.stage.clock = lab.stage.clip.length-.01
	await frames(4)
	check(lab.stage.playing and lab.stage.clock<.15,"loop wraps")
	lab.speeds.item_selected.emit(1)
	check(is_equal_approx(lab.stage.rate,.5),"half-speed playback")

	for dimensions in [Vector2i(540,960),Vector2i(960,540)]:
		root.size = dimensions
		await wait_layout()
		var area: Rect2 = lab.safe.get_global_rect()
		var stage: Rect2 = lab.stage.get_global_rect()
		check(area.encloses(lab.game.get_global_rect()) and area.encloses(lab.compare.get_global_rect())
			and area.encloses(stage) and stage.size.y>200.,"portrait and landscape controls fit")

	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler-cloth-study" and lab.stage.actor.cloth_profile.id=="traveler-soft-study"
		and lab.selected.id=="UALWalk" and lab.stage.actor.rig.get_bone_count()==91
		and "Soft / wind study" in lab.profile_caption.text,"model selector loads same rig with the Blender study profile")
	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler-sleeve-study" and lab.stage.actor.cloth_profile.id=="traveler-sleeve-study"
		and lab.selected.id=="UALWalk" and lab.stage.actor.rig.get_bone_count()==91
		and "Sleeve inertia study" in lab.profile_caption.text,"sleeve study is selectable without changing the active clip")
	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler" and lab.stage.actor.cloth_profile.id=="traveler-default",
		"model selector restores baseline")

	var actor = lab.stage.actor
	var lead: int = actor.rig.find_bone("LeftUpperLeg")
	var length: float = actor.rig.get_bone_rest(lead).origin.length()
	var measurements := {}
	for near in [false,true]:
		lab.stage.near_view = near
		lab.stage.update_view()
		var data := sample_boots(actor)
		for index in lab.visible_clips.size():
			lab.select_index(index)
			lab.stage.playing = false
			var range_y := Vector2(INF,-INF)
			for frame in 13:
				lab.stage.clock = lab.stage.clip.length*frame/12.
				lab.stage.draw_pose(1./60.)
				var height := boot_height(actor,data)
				range_y = Vector2(minf(range_y.x,height),maxf(range_y.y,height))
			if not measurements.has(lab.selected.id):
				measurements[lab.selected.id] = []
			measurements[lab.selected.id].append([range_y.x*1000.,range_y.y*1000.])
			var pose: Transform3D = actor.rig.get_bone_global_pose(lead)
			if not pose.is_finite() or range_y.x<-.035 or absf(actor.rig.get_bone_pose_position(lead).length()-length)>.0001:
				failed = true
		check(not failed,"finite poses, stable leg length and bounded sole depth at detail "+str(near))
	print("LAB boot floor mm at far/near detail ",JSON.stringify(measurements))
	check(measurements.size()==lab.catalog.clips.size() and measurements.size()>=22,"all licensed and authored clips sampled in both LODs")

	click(lab.game)
	await scene_changed
	await frames(14)
	var island = current_scene
	check(island.model.rig.get_bone_count()==91 and island.player.is_on_floor(),"Game test enters the ordinary island")
	var start: Vector2 = island.controls.center()+Vector2.UP*60
	touch(start,true,1)
	await frames(25)
	touch(start,false,1)
	await frames(20)
	var place: Vector3 = island.player.position
	var angle: Vector3 = island.arm.rotation
	var id: int = island.model.get_instance_id()
	touch(island.controls.LAB.get_center(),true,6)
	touch(island.controls.LAB.get_center(),false,6)
	await frames(7)
	check(is_instance_valid(island.lab) and island.player.position.is_equal_approx(place),"launcher freezes the island")
	click(island.lab.game)
	await frames(8)
	check(island.lab==null and island.model.get_instance_id()==id and island.arm.rotation.is_equal_approx(angle)
		and island.player.position.distance_to(place)<.02 and island.controls.fingers.is_empty(),"returns to same island and clears touches")
	touch(island.controls.jump_center(),true,2)
	touch(island.controls.jump_center(),false,2)
	await frames(8)
	check(island.player.position.y>place.y+.2,"new gameplay input after returning")
	quit(int(failed))
