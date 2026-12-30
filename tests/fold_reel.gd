extends "res://tests/movement.gd"

# Same camera for both builds. The first shot shows the front and side
# of the sleeve. The second holds the waist and back pleats in frame.
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(40)
	var hud: Control = current_scene.controls
	var origin: Vector2 = hud.center()
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	current_scene.change_distance(-200)
	eye.fov = 34.
	eye.current = true
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var folder := "res://build/fold_detail"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for i in 150:
		match i:
			6,78: touch(origin+Vector2.UP*65,true,1)
			56,132: touch(origin,false,1)
			106: touch(hud.dash_center(),true,2)
			125: touch(hud.dash_center(),false,2)
		await frames(2)
		if "--spacing" in OS.get_cmdline_user_args():
			spacing(i)
			continue
		var aim: Vector3 = current_scene.player.position+Vector3(.19,.872,0.)
		var offset := Vector3(1.09,.086,-.82)
		if i>=72:
			aim = current_scene.player.position+Vector3.UP*.847
			offset = Vector3(.285,.074,1.22)
		eye.position = aim+offset
		eye.look_at(aim)
		eye.force_update_transform()
		RenderingServer.force_draw(false,1./30.)
		print("FRAME ",i," ",current_scene.player.position)
		if root.get_texture().get_image().save_jpg(folder+"/%04d.jpg"%i,.97)!=OK:
			quit(1)
			return
	quit()

# Same rest landmarks on the rear two ridges, their valley and the
# outer sleeve shell. No dependence on the names of new controls.
var marks := []
func spacing(frame: int) -> void:
	var actor = current_scene.model
	if marks.is_empty():
		var part: MeshInstance3D = actor.meshes[0]
		var a := part.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var j: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var stride := w.size()/v.size()
		for target: Vector3 in [Vector3(26,740,-138),Vector3(61,740,-128),Vector3(74,740,-141),
				Vector3(310,670,51),Vector3(325,670,61),Vector3(342,670,89)]:
			var idx := 0
			for k in v.size():
				if v[k].distance_squared_to(target*.001)<v[idx].distance_squared_to(target*.001): idx = k
			print("MARK ",idx," ",v[idx])
			var row := []
			for k in range(idx*stride,(idx+1)*stride):
				if w[k]>0.:
					row.append([actor.rig.find_bone(part.skin.get_bind_name(j[k])),part.skin.get_bind_pose(j[k])*v[idx],w[k]])
			marks.append(row)
	var points := PackedVector3Array()
	for row in marks:
		var pos := Vector3.ZERO
		for b in row: pos += (actor.rig.get_bone_global_pose(b[0])*b[1])*b[2]
		points.append(pos*1000.)
	for i in [0,3]:
		var a := points[i]-points[i+1]
		var b := points[i+2]-points[i+1]
		print("SPAN ",frame," ",i," ",(a-b).length()," ",rad_to_deg(a.angle_to(b)))
