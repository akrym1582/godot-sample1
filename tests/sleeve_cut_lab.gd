extends "res://tests/motion_lab.gd"

func enabled(coat) -> bool:
	if coat.continuous==null or not coat.continuous.cut_study: return false
	if coat.continuous.strain_rates!=OS.get_cmdline_user_args().has("--strain-rates"): return false
	var args:=OS.get_cmdline_user_args()
	var s=coat.continuous
	if s.native_enabled!=args.has("--native-panel"): return false
	if s.native_enabled:
		if s.panels.size()!=2: return false
		for panel in s.panels:
			if panel.solved_steps()<=0 or panel.backend()!=("panel-jph-dihedral-v1" if args.has("--jolt-folds") else "panel-material-v1"): return false
	if s.coupled!=args.has("--coupled-sleeve"): return false
	if s.sweep_arm!=args.has("--swept-arm"): return false
	if (s.probe!=null)!=(args.has("--native-sleeve") or args.has("--stock-soft")): return false
	if s.probe and s.probe.native!=args.has("--native-sleeve"): return false
	return s.local_folds==args.has("--local-folds")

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
