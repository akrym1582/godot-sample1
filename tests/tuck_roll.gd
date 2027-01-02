extends "res://tests/motion_lab.gd"
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	root.size=Vector2i(720,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var lab=current_scene.lab
	await wait_layout()
	var stage=lab.stage
	RenderingServer.render_loop_enabled=false
	for i in lab.visible_clips.size():
		if lab.visible_clips[i].id=="UAL1_Roll":
			lab.select_index(i)
			break
	check(lab.selected.id=="UAL1_Roll","Forward roll selected")
	var clip=lab.get_clip(lab.selected)
	stage.select(clip,0.,false,float(lab.selected.get("stage_lift",0.)))
	stage.playing=false
	var camera:Camera3D=stage.camera
	camera.size=1.45
	for tick in range(1,210):
		stage.clock=minf(tick/60.,clip.length)
		stage.draw_pose(1./60.)
		if tick in [8,32,40,209]:
			var rig=stage.actor.rig
			var target:Vector3=rig.to_global(rig.get_bone_global_pose(rig.find_bone("Chest")).origin)
			for angle in [0,55,130]:
				var a:=deg_to_rad(angle)
				camera.global_position=target+Vector3(3*sin(a),.3,3*cos(a))
				camera.look_at(target)
				camera.force_update_transform()
				await process_frame
				RenderingServer.force_draw()
				root.get_texture().get_image().save_jpg(args[0]+"/roll-%d-%d.jpg"%[tick,angle],.95)
	var status: Array=stage.actor.panel_status()
	check(status[0]=="panel-sweep-v1" and status[2]==status[0] and mini(status[1],status[3])>=209,"native roll")
	print("ROLL ",status)
	quit(int(failed))
