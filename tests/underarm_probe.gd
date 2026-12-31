extends "res://tests/cloth_profiles.gd"

# Offline trace for the body-side gusset. Select actual vertices influenced
# by the underarm sheet and evaluate the same skin transforms as the render mesh.
const Coat := preload("res://avatar/kosode.gd")
const Lab := preload("res://motion_lab/lab.gd")

func gusset_vertices(coat: Coat) -> Array:
	var arrays := coat.mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var end := Coat.GUSSET+Coat.SUPPORT.size()*3*Coat.C
	var result := [[],[]]
	var counts := [0,0]
	for i in points.size():
		var p := points[i]
		if p.y<=.93 or p.y>=1.33 or absf(p.x)>=.235:
			continue
		var weight := 0.
		var first := 8*i
		for k in range(first,first+8):
			if joints[k]>=Coat.GUSSET and joints[k]<end:
				weight+=weights[k]
		if weight<=.18:
			continue
		var side := int(p.x<0.)
		if counts[side]%3==0:
			result[side].append([p,joints.slice(first,first+8),weights.slice(first,first+8)])
		counts[side]+=1
	return result

func measure(coat: Coat, selected: Array, scale: Transform3D, side: int) -> Array:
	var center := Vector3.ZERO
	for vertex: Array in selected:
		var point: Vector3 = vertex[0]
		for i in 8:
			center+=(coat.frames[vertex[1][i]]*point)*vertex[2][i]
	center=scale*(center/selected.size())
	var seam := Vector3.ZERO
	for c in Coat.W:
		seam+=coat.pins[side*Coat.W+c]/Coat.W
	var rail := side*Coat.C+4
	var underarm := scale*coat.net[side*Coat.PANEL+Coat.C*2+4]
	var guide := scale*coat.contact_line[rail]
	return [(scale*seam).z,center.x,center.y,center.z,guide.z,underarm.y,underarm.z]

func start_game(entry: Dictionary, near: bool) -> Node:
	var game := Game.instantiate()
	game.model.registration=entry
	root.add_child(game)
	current_scene=game
	game.set_process(false)
	game.model.update_detail(2.7 if near else 4.8)
	return game

func start_lab(entry: Dictionary, near: bool) -> Node:
	var lab := Lab.new()
	lab.initial_registration=entry
	root.add_child(lab)
	current_scene=lab
	lab.stage.near_view=near
	lab.stage.update_view()
	return lab

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var hz := int(args[0]) if args.size()>0 else 60
	check(hz in [30,60,90],"trace rate is 30, 60 or 90 Hz")
	if failed:
		quit(1)
		return
	Engine.physics_ticks_per_second=hz
	var models: Array = Registry.read().models
	var index := 3
	if args.has("drape"): index=4
	if args.has("hanging"): index=5
	if args.has("free-sleeve"): index=6
	var entry: Dictionary = models[index]
	for mode in ["game","lab"]:
		for near in [false,true]:
			if current_scene:
				var old := current_scene
				root.remove_child(old)
				old.queue_free()
			var scene := start_game(entry,near) if mode=="game" else start_lab(entry,near)
			var actor = scene.model if mode=="game" else scene.stage.actor
			var coat: Coat = actor.coat
			var selected := gusset_vertices(coat)
			var both: bool = not selected[0].is_empty() and not selected[1].is_empty()
			check(both,"sampled body-side gusset on both sleeves")
			if not both:
				continue
			await frames(hz/4)
			var rows := []
			for tick in roundi(4.3*hz):
				if mode=="game":
					var hud = scene.controls
					if tick==roundi(.25*hz):
						touch(hud.center()+Vector2.UP*48,true,1)
					if tick==roundi(2.9*hz):
						touch(hud.center(),false,1)
						touch(hud.center()+Vector2.DOWN*48,true,1)
					if tick==roundi(3.65*hz):
						touch(hud.center(),false,1)
				await physics_frame
				var transform := coat.frames[0].affine_inverse()
				rows.append([measure(coat,selected[0],transform,0),measure(coat,selected[1],transform,1)])
			print("UNDERARM ",JSON.stringify({"mode":mode,"near":near,"hz":hz,"counts":[selected[0].size(),selected[1].size()],
				"columns":["seam_z","mesh_x","mesh_y","mesh_z","guide_z","net_y","net_z"],"rows":rows}))
	quit(int(failed))
