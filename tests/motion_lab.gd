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

func verify_rest_contract() -> void:
	const Registry = preload("res://motion_lab/model_registry.gd")
	var model := Registry.default_model()
	var body := (load(model.far) as PackedScene).instantiate() as Node3D
	var rig := body.get_node("Skeleton3D") as Skeleton3D
	var joint := rig.find_bone("LeftLowerArm")
	var rest := rig.get_bone_rest(joint)
	rest.origin.x += .01
	rig.set_bone_rest(joint,rest)
	check("rest transforms" in Registry.body_error(body,false,model),"registry rejects same hierarchy with changed canonical rest")
	body.free()

func measure_clip(lab, actor, data: Dictionary, lead: int, length: float) -> Dictionary:
	var action: Animation = lab.stage.clip
	var rig: Skeleton3D = actor.rig
	var range_y := Vector2(INF,-INF)
	var first: Array[Quaternion] = []
	var latest: Array[Quaternion] = []
	var hips_id := rig.find_bone("Hips")
	var initial := Vector3.ZERO
	var seam_height := 0.
	var valid := action.length>=.06 and action.length<=30. and is_finite(action.length)
	for frame in 25:
		lab.stage.clock = action.length*frame/24.
		lab.stage.sample_joints()
		var height := boot_height(actor,data)
		range_y = Vector2(minf(range_y.x,height),maxf(range_y.y,height))
		var hips := rig.get_bone_global_pose(hips_id).origin
		for bone in rig.get_bone_count():
			var pose := rig.get_bone_global_pose(bone)
			valid = valid and pose.is_finite()
			if frame==0: first.append(rig.get_bone_pose_rotation(bone))
			if frame==24: latest.append(rig.get_bone_pose_rotation(bone))
		if frame==0: initial = hips
		if frame==24: seam_height = absf(initial.y-hips.y)
		valid = valid and Vector2(hips.x-initial.x,hips.z-initial.z).length()<.001
		valid = valid and absf(rig.get_bone_pose_position(lead).length()-length)<.0001
	var seam_angle := 0.
	for i in first.size():
		seam_angle = maxf(seam_angle,rad_to_deg(first[i].angle_to(latest[i])))
	return {"valid":valid,"floor_mm":[range_y.x*1000.,range_y.y*1000.],"seconds":action.length,
		"seam_deg":seam_angle,"seam_y_mm":seam_height*1000.}

func run() -> void:
	root.size = Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab = current_scene.lab
	await wait_layout()
	check(lab.stage.actor.rig.get_bone_count()==91 and lab.selected.id=="Female1Walk","Motion Lab is the default app")
	check(lab.stage.actor.cloth_profile.woven_sleeve and lab.stage.actor.coat.woven_sleeve,
		"Motion Lab starts with the woven Free sleeve")
	verify_rest_contract()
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
	check(lab.stage.actor.registration.id=="traveler-woven-shaped" and lab.stage.actor.coat.shaped_sleeve
		and lab.selected.id=="UALWalk" and "Rounded" in lab.game.text,
		"one tap selects the rounded hem without changing the motion")
	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler" and lab.stage.actor.cloth_profile.id=="traveler-default",
		"the original Traveler remains selectable")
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
	check(lab.stage.actor.cloth_profile.inertial_sleeve and not lab.stage.actor.coat.underarm_drape and lab.selected.id=="UALWalk"
		and "Inertial" in lab.game.text,"inertial comparison has its own game entry")
	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler-drape-study" and lab.stage.actor.coat.underarm_drape
		and lab.selected.id=="UALWalk" and "Drape" in lab.game.text,"drape comparison loads the underarm transfer and preserves the clip")
	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler-hanging-study" and lab.stage.actor.coat.hanging_sleeve
		and lab.selected.id=="UALWalk" and "Hanging" in lab.game.text,"hanging sleeve can be compared with the same clip")
	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler-free-sleeve-study" and lab.stage.actor.coat.free_sleeve
		and lab.selected.id=="UALWalk" and "Free sleeve" in lab.game.text,"free sleeve keeps the current clip")
	click(lab.model_button)
	await frames(6)
	check(lab.stage.actor.registration.id=="traveler-woven-sleeve" and lab.stage.actor.cloth_profile.woven_sleeve,
		"model selector returns to woven Free sleeve")
	click(lab.browse)
	await wait_layout()
	check(lab.browser.visible and lab.matches.item_count==lab.catalog.clips.size()
		and lab.matches.get_v_scroll_bar().value==0.,"browse opens at the first row of the expanded catalog")
	for i in lab.origin_picker.item_count:
		if lab.origin_picker.get_item_text(i)=="Quaternius UAL 2":
			lab.origin_picker.select(i)
			lab.origin_picker.item_selected.emit(i)
	check(lab.matches.item_count>=6 and lab.matches.item_count<lab.catalog.clips.size(),"find filters by official pack")
	lab.search.text = "ledge"
	lab.search.text_changed.emit(lab.search.text)
	check(lab.matches.item_count==1,"find searches motion labels")
	click(lab.browse_open)
	await frames(6)
	check(not lab.browser.visible and lab.selected.id=="UAL2_ClimbUp_1m" and lab.stage.clock>0.,"browse plays a newly imported animation")
	lab.category.select(6)
	lab.category.item_selected.emit(6)
	check(lab.visible_clips.size()>=3 and lab.selected.category=="Magic","magic category selects its own entries")
	lab.category.select(0)
	lab.category.item_selected.emit(0)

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
			var probe := measure_clip(lab,actor,data,lead,length)
			if not measurements.has(lab.selected.id):
				measurements[lab.selected.id] = []
			measurements[lab.selected.id].append(probe)
			if not probe.valid or probe.floor_mm[0]<-35.:
				check(false,"invalid pose or floor depth for "+lab.selected.id+": "+str(probe))
			if lab.selected.get("study",false):
				var origin: Dictionary = lab.catalog.sources[lab.selected.source]
				var valid: bool = origin.sha256.length()==64 and origin.has("member") and origin.has("source_root")
				var track_count := 46 if origin.get("finger_tracks",false) else 16
				valid = valid and lab.stage.clip.get_track_count()==track_count
				valid = valid and absf((lab.selected.samples_60hz-1.)/60.-probe.seconds)<.002
				if lab.selected.loop: valid = valid and probe.seam_deg<18. and probe.seam_y_mm<25.
				if not valid: check(false,"invalid metadata, tracks or seam for "+lab.selected.id+": "+str(probe))
		check(not failed,"finite poses, in-place pelvis, stable leg length and bounded sole depth at detail "+str(near))
	print("LAB poses at far/near detail ",JSON.stringify(measurements))
	check(measurements.size()==lab.catalog.clips.size() and measurements.size()>=54,"all licensed and authored clips sampled in both LODs")

	root.size = Vector2i(540,960)
	await wait_layout()
	click(lab.game)
	await scene_changed
	await frames(14)
	var island = current_scene
	check(island.model.rig.get_bone_count()==91 and island.player.is_on_floor(),"Game test enters the ordinary island")
	check(island.model.coat.woven_sleeve,"Game test uses woven Free sleeve on the island")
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

	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	lab = current_scene.lab
	await wait_layout()
	for i in 5:
		click(lab.model_button)
		await frames(5)
	click(lab.game)
	await scene_changed
	await frames(14)
	island = current_scene
	check(island.model.cloth_profile.inertial_sleeve and not island.model.coat.underarm_drape and island.model.rig.get_bone_count()==91,
		"launching Game test with Inertial uses the inertial solver on the island")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	lab = current_scene.lab
	await wait_layout()
	for i in 6:
		click(lab.model_button)
		await frames(5)
	click(lab.game)
	await scene_changed
	await frames(14)
	island = current_scene
	check(island.model.registration.id=="traveler-drape-study" and island.model.coat.underarm_drape
		and island.model.rig.get_bone_count()==91,"launching Drape enters the island with the new transfer")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	lab = current_scene.lab
	await wait_layout()
	for i in 7:
		click(lab.model_button)
		await frames(5)
	click(lab.game)
	await scene_changed
	await frames(14)
	island = current_scene
	check(island.model.registration.id=="traveler-hanging-study" and island.model.coat.hanging_sleeve
		and island.model.rig.get_bone_count()==91,"launching Hanging enters the island with its seam and cuff constraints")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	lab = current_scene.lab
	await wait_layout()
	for i in 8:
		click(lab.model_button)
		await frames(5)
	click(lab.game)
	await scene_changed
	await frames(14)
	island = current_scene
	check(island.model.registration.id=="traveler-free-sleeve-study" and island.model.coat.free_sleeve
		and island.model.coat.hanging_sleeve and island.model.rig.get_bone_count()==91
		and not island.model.coat.woven_sleeve,
		"launching the earlier Free sleeve keeps its unmodified solver")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	lab = current_scene.lab
	await wait_layout()
	click(lab.model_button)
	await frames(6)
	click(lab.model_button)
	await frames(6)
	click(lab.game)
	await scene_changed
	await frames(14)
	island = current_scene
	check(island.model.registration.id=="traveler" and not island.model.coat.free_sleeve,
		"the explicit original Traveler selection is retained into the island")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	lab = current_scene.lab
	await wait_layout()
	click(lab.model_button)
	await frames(6)
	click(lab.game)
	await scene_changed
	await frames(14)
	island = current_scene
	check(island.model.registration.id=="traveler-woven-shaped" and island.model.coat.shaped_sleeve
		and island.model.rig.get_bone_count()==91 and island.player.is_on_floor(),
		"Game test carries the rounded hem into the same 91-bone island")
	quit(int(failed))
