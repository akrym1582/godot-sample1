extends "res://tests/movement.gd"
const Island = preload("res://island.gd")

func walk_to(goal: Vector2) -> bool:
	var body := current_scene.player as CharacterBody3D
	var stick: Vector2 = current_scene.controls.center()
	for i in 550:
		var offset := goal-Vector2(body.position.x,body.position.z)
		if offset.length() < 0.32:
			return true
		drag(stick+offset.normalized()*68,2)
		await physics_frame
	print("Blocked toward ",goal," at ",body.position)
	return false

# Check every physics step, including the ground-to-deck transition.
func cross_floor(target_z: float,edge: float,top: float,sign_z: float,hold: int = 0) -> bool:
	var body := current_scene.player as CharacterBody3D
	var stick: Vector2 = current_scene.controls.center()
	var direction := signf(target_z-body.position.z)
	drag(stick+Vector2.DOWN*direction*68,2)
	var supported := true
	var count := 0
	var reached := false
	for i in 540:
		var before := body.position.y
		await physics_frame
		if not body.is_on_floor() or absf(body.position.y-before)>0.082:
			supported = false
		if (body.position.z-edge)*sign_z>0.1:
			count += 1
			if absf(body.position.y-top)>0.022:
				supported = false
		if (body.position.z-target_z)*direction>=0:
			reached = true
			if hold<=0:
				break
			hold -= 1
	drag(stick,2)
	print("Surface samples ",count," at ",body.position)
	return reached and supported and count>0

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(4)
	var island := current_scene.island as Island
	# Both end points of each exposed skyline span extend below the
	# trough, even where sample 767 wraps to 0 in either ring.
	var ridge := island.get_node("Headlands") as MeshInstance3D
	var arrays := ridge.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var spans := {}
	for i in range(0,indices.size(),6):
		spans[indices[i]] = indices[i+2]
	var supported := true
	for layer in 2:
		for i in 768:
			var a := 2*(768*layer+i)
			var b := 2*(768*layer+(i+1)%768)
			if maxf(vertices[a+1].y,vertices[b+1].y)>=island.ground.SEA-.05:
				if spans.get(a,-1)!=b or maxf(vertices[a].y,vertices[b].y)>=island.ground.SEA-.05:
					supported = false
	print("Headland triangles ",indices.size()/3)
	check(supported and spans.size()>0 and spans.size()<1536,"headlands meet sea across all visible spans")
	var equivalent := true
	for z in range(-176,177,4):
		for x in range(-176,177,4):
			var p := Vector2(x,z)
			var reference := minf(10,p.length()-5.)
			for trail in island.ground.trails:
				for j in range(1,trail.size()):
					var closest := Geometry2D.get_closest_point_to_segment(p,trail[j-1],trail[j])
					reference = minf(reference,p.distance_to(closest))
			if not is_equal_approx(reference,island.ground.road(p)):
				equivalent = false
	check(equivalent,"trail bins match exhaustive distances across cell boundaries")
	var first := island.layout.duplicate(true)
	var manifest := FileAccess.open("res://build/layout.json",FileAccess.WRITE)
	if manifest:
		manifest.store_string(JSON.stringify(first,"  ",true,true))
		manifest.close()
	var count := island.generated.get_child_count()
	var far_count := 0
	var far_calls := 0
	var tinted := true
	for view in island.generated.get_children():
		if view is MultiMeshInstance3D and view.multimesh.use_custom_data:
			far_calls += 1
			tinted = tinted and view.multimesh.use_colors
			far_count += view.multimesh.instance_count
	check(tinted and far_count==246 and far_calls<=48,"batched far trees")
	var home_id := island.get_node("Homes/Aster").get_instance_id()
	island.regenerate()
	check(first==island.layout and count==island.generated.get_child_count(),"seed and regenerated nodes")
	check(island.get_node("Homes/Aster").get_instance_id()==home_id,"preserve fixed village")
	var valid := true
	var trees := 0
	for i in first.size():
		var e: Dictionary = first[i]
		if e.id<4:
			trees += 1
		if not island.allowed(e.point) or not is_equal_approx(e.height,island.ground.sample(e.point)):
			valid = false
		for j in i:
			if e.point.distance_squared_to(first[j].point) < 23:
				valid = false
	for key: Vector3i in island.batches:
		if key.z>=6:
			for instance: Transform3D in island.batches[key]:
				var p := instance.origin
				if absf(p.x)<6 and p.z>=-103 and p.z<=-93:
					valid = false
	check(valid and trees==246 and first.size()-trees==40,"spacing, height, exclusion zones and totals")
	for route in island.get_node("Trails").get_children():
		var points: PackedVector2Array = island.ground.trails[route.get_index()]
		var hud := current_scene.controls as Control
		touch(hud.center(),true,2)
		touch(hud.dash_center(),true,3)
		for p in points:
			if route.name in ["Lookout","Pier"] and p==points[-1]:
				break
			check(await walk_to(p),str(route.name," outbound ",p))
		if route.name == "Lookout":
			check(await walk_to(Vector2(0,-92)),"lookout approach")
			check(await cross_floor(-101.4,-94.16,24.018,-1,12),"lookout planks to railing")
			check(current_scene.player.position.z > -101.62,"north rail stops player")
			check(await cross_floor(-92,-94.16,24.018,-1),"lookout planks to hill")
		if route.name == "Pier":
			check(await walk_to(Vector2(0,128)),"pier approach")
			check(await cross_floor(159.3,130,-1.68,1,12),"pier planks to end")
			check(current_scene.player.position.z < 159.51,"pier end")
			check(await cross_floor(128,130,-1.68,1),"pier planks to beach")
		points = points.duplicate()
		if route.name in ["Lookout","Pier"]:
			points.remove_at(points.size()-1)
		points.reverse()
		for p in points:
			check(await walk_to(p),str(route.name," return ",p))
		touch(hud.center(),false,2)
		touch(hud.dash_center(),false,3)
		await frames(3)
		check(current_scene.player.is_on_floor(),"back on plaza")
	var stick: Vector2 = current_scene.controls.center()
	touch(stick,true,2)
	touch(current_scene.controls.dash_center(),true,3)
	check(await walk_to(Vector2(-8,0)),"cottage path")
	check(await cross_floor(-6.42,-5.9,0.045,-1,12),"cottage threshold")
	var body := current_scene.player as CharacterBody3D
	check(body.position.z < -6 and body.position.z > -7.2,"cottage collision")
	check(await cross_floor(-4,-5.9,0.045,-1),"leave threshold")
	current_scene.home()
	await frames(4)
	touch(stick,true,2)
	touch(current_scene.controls.dash_center(),true,3)
	for p in [Vector2(0,28),Vector2(-6,64),Vector2(0,104),Vector2(5,124),Vector2(5,141)]:
		check(await walk_to(p),"approach shallows")
	drag(stick+Vector2.DOWN*70,2)
	await frames(60)
	check(body.position.z > 141 and body.position.z<144,"deep water limit")
	touch(Vector2(current_scene.controls.size.x-100,50),true,4)
	await frames(4)
	check(body.position.length()<0.05,"return from shallows")
	quit(1 if failed else 0)
