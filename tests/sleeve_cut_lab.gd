extends "res://tests/motion_lab.gd"

func enabled(coat) -> bool:
	return coat.continuous!=null and coat.continuous.cut_study

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab = current_scene.lab
	await wait_layout()
	check(lab.stage.actor.coat.continuous==null,"default Woven does not enable the debug study")
	click(lab.model_button)
	await frames(8)
	check(lab.stage.actor.registration.id=="traveler-woven-shaped" and enabled(lab.stage.actor.coat),
		"selecting Rounded in Motion Lab uses the continuous sleeve study")
	check(lab.stage.actor.rig.get_bone_count()==91,"study has the 91-bone character")
	var start: float = lab.stage.clock
	await frames(20)
	check(lab.stage.clock!=start,"motion plays with the study enabled")
	click(lab.lod)
	await frames(12)
	check(not lab.stage.near_view and enabled(lab.stage.actor.coat),"far LOD keeps the study active")
	click(lab.game)
	await scene_changed
	await frames(14)
	check(current_scene.model.registration.id=="traveler-woven-shaped" and enabled(current_scene.model.coat),
		"Game test opens the island with the same debug study")
	quit(int(failed))
