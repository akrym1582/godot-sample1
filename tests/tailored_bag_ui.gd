extends "res://tests/motion_lab.gd"
## Smoke the production entry, including the actual registry and both display meshes.

func run() -> void:
	root.size = Vector2i(540,960)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab=current_scene.lab
	await wait_layout()
	await frames(20)
	check(lab.models.size()==1 and not lab.model_button.visible and lab.catalog.clips.size()==72,"one model and 72 motions")
	verify_actor(lab.stage.actor)
	verify_catalog(lab)
	var was_near: bool=lab.stage.actor.close
	click(lab.lod)
	await wait_layout()
	await frames(20)
	check(lab.stage.actor.close!=was_near,"other display mesh is active")
	verify_actor(lab.stage.actor)
	click(lab.game)
	await scene_changed
	await frames(20)
	check(current_scene.arm_ready,"Island first physics frame")
	verify_actor(current_scene.model)
	quit(int(failed))

func verify_catalog(lab) -> void:
	var actor = lab.stage.actor
	var lead: int=actor.rig.find_bone("LeftUpperLeg")
	var length: float=actor.rig.get_bone_rest(lead).origin.length()
	var original: bool=lab.stage.near_view
	for near in [false,true]:
		lab.stage.near_view=near
		lab.stage.update_view()
		var data := sample_boots(actor)
		for index in lab.visible_clips.size():
			lab.select_index(index)
			lab.stage.playing=false
			var sample := measure_clip(lab,actor,data,lead,length)
			if not sample.valid or sample.floor_mm[0]<-35.:
				check(false,"pose "+lab.selected.id+" invalid at detail "+str(near))
		check(lab.visible_clips.size()==72 and not failed,"72 valid poses at detail "+str(near))
	lab.stage.near_view=original
	lab.stage.update_view()

func verify_actor(actor) -> void:
	check(actor.registration.near=="res://panel/bodies/Traveler.scn" and
		actor.registration.far=="res://panel/bodies/TravelFar.scn","staged master is active")
	check(actor.rig.get_bone_count()==91 and actor.meshes[3].mesh.get_blend_shape_count()==1,
		"91 bones and Blink")
	var count: Array=actor.panel_status()
	check(count.size()==5 and count[0]=="panel-sweep-v1" and count[2]==count[0]
		and count[1]>0 and count[3]>0 and count[4]==60,"live native sleeve: "+str(count))
