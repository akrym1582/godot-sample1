extends Node3D

const Terrain = preload("res://terrain.gd")
const Village = preload("res://village.gd")
const Flora = preload("res://flora.gd")
const Craft = preload("res://craft.gd")
const SEED := 981244
const TREES := 246
const ROCKS := 40
var ground: Terrain
var layout: Array[Dictionary] = []
var distant: Array[ArrayMesh] = []
var meshes: Array[ArrayMesh] = []
var generated := Node3D.new()
var static_mat := ShaderMaterial.new()
var leaf_mat := ShaderMaterial.new()
var far_mat: ShaderMaterial
var batches := {}
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	ground = Terrain.new(self)
	preload("res://art.gd").light(self,ground.grain)
	ground.build(self)
	for mat in [static_mat,leaf_mat]:
		mat.shader = preload("res://landscape.gdshader")
		mat.set_shader_parameter("grain",ground.grain)
		mat.set_shader_parameter("foliage",mat == leaf_mat)
	leaf_mat.set_shader_parameter("leaves",Flora.crown_texture())
	far_mat = leaf_mat.duplicate()
	far_mat.set_shader_parameter("far_start",36.)
	for i in 4:
		meshes.append(Flora.tree(i,leaf_mat))
		distant.append(Flora.far_tree(i,far_mat))
	for i in 2:
		meshes.append(Flora.rock(i,static_mat))
	for i in 5:
		meshes.append(Flora.tuft(i,leaf_mat))
	build_village()
	generated.name = "Generated"
	add_child(generated)
	regenerate()

func item(mesh: Mesh,p: Vector3,yaw: float = 0.0) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = p
	part.rotation.y = yaw
	add_child(part)

func block(parent: Node3D,p: Vector3,size: Vector3) -> void:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.position = p
	body.add_child(hit)
	parent.add_child(body)

func build_village() -> void:
	var garden := Village.garden(static_mat)
	for house: Marker3D in $Homes.get_children():
		item(Village.cottage(house.get_index(),static_mat),house.position,house.rotation.y)
		item(garden,house.position,house.rotation.y)
		block(self,house.position+house.basis*Village.STEP_CENTER,Village.STEP_SIZE)
		block(self,house.position+house.basis*Vector3(0,1.2,2.9),Vector3(1.3,2.4,0.14))
		block(self,house.position+Vector3.UP*1.95,Vector3(7.1,3.9,5.6))
		for side in [-1,1]:
			block(self,house.position+house.basis*Vector3(2.82*side,0.42,3.6),Vector3(2.85,0.85,1.76))
			block(self,house.position+house.basis*Vector3(side,1.27,3.7),Vector3(0.16,2.54,0.16))
	var lamp := Village.lantern(static_mat)
	var bench := Village.bench(static_mat)
	var plaza_tree := meshes[1]
	for side in [-1,1]:
		var p := Vector3(side*4.2,0,4.2)
		item(bench,p,PI)
		block(self,p+Vector3.UP*0.5,Vector3(2.1,1,0.6))
		item(plaza_tree,Vector3(4*side,0,-4))
		for z in [-18,19]:
			var post := Vector3(side*2.9,0,z)
			item(lamp,post)
			block(self,post+Vector3.UP*1.4,Vector3(0.29,2.8,0.29))
		block(self,Vector3(4*side,2,-4),Vector3(0.54,4,0.54))
	var pier := Vector3(0,ground.sample(Vector2(0,130)),130)
	item(Village.pier(static_mat),pier)
	block(self,pier+Vector3(0,-0.11,15),Vector3(3.6,0.22,30))
	for side in [-1,1]:
		block(self,pier+Vector3(1.64*side,0.3,15),Vector3(0.24,0.6,30))
	# Small ledges on the strand flank the open approach to the pier.
	for i in 8:
		var x := (10.0+i*2.57)*(-1 if i%2 else 1)
		var z := 133.0+sin(i*3.83)*4.3
		var y := ground.sample(Vector2(x,z))
		item(Flora.rock(i+4,static_mat),Vector3(x,y,z),i*1.7)
		block(self,Vector3(x,y+0.35,z),Vector3(1.9,1,1.8))
	var deck := Craft.new()
	var deck_origin := Vector3(0,ground.sample(Vector2(0,-98))+0.018,-102)
	for i in 28:
		deck.box(Vector3(0,-0.11,0.14+i*0.28),Vector3(10,0.22,0.27),Village.WOOD.lightened(deck.rng.randf()*0.16))
	for i in 6:
		deck.box(Vector3(i*2-5,0.46,0),Vector3(0.11,1.1,0.11),Village.WOOD)
	for y in [0.45,1.0]:
		deck.box(Vector3(0,y,0),Vector3(10.2,0.09,0.1),Village.TRIM)
	item(deck.finish(static_mat),deck_origin)
	# One continuous slab spans the 28 planks, including their 1 cm seams.
	block(self,deck_origin+Vector3(0,-0.11,3.92),Vector3(10,0.22,7.84))
	block(self,deck_origin+Vector3.UP*0.5,Vector3(10.1,1,0.12))

func allowed(p: Vector2) -> bool:
	if ground.shore(p)<19 or ground.road(p)<4.35:
		return false
	if absf(p.x)<25 and absf(p.y)<17 or p.distance_to(Vector2(0,-98))<14 or (absf(p.x)<8 and p.y < -47):
		return false
	if absf(ground.sample(p+Vector2.RIGHT)-ground.sample(p-Vector2.RIGHT))>0.87:
		return false
	return absf(ground.sample(p+Vector2.UP)-ground.sample(p-Vector2.UP))<=0.87

func regenerate() -> void:
	for child in generated.get_children():
		child.free()
	batches.clear()
	layout.clear()
	rng.seed = SEED
	var attempts := 0
	while layout.size()<TREES+ROCKS and attempts<8000:
		attempts += 1
		var p := Vector2(rng.randf_range(-131,131),rng.randf_range(-131,131))
		if layout.size()<108:
			p = Vector2(rng.randf_range(-108,-32),rng.randf_range(-34,34))
		if not allowed(p):
			continue
		var tree := layout.size()<TREES
		if tree and p.x>32 and absf(p.y)<36:
			continue
		var free_spot := true
		for prior in layout:
			if p.distance_squared_to(prior.point)<23:
				free_spot = false
				break
		if not free_spot:
			continue
		var id := rng.randi_range(0,3) if tree else rng.randi_range(4,5)
		var scale_factor := rng.randf_range(0.7,1.24)
		var yaw := rng.randf_range(0,TAU)
		var pos := Vector3(p.x,ground.sample(p),p.y)
		layout.append({"id":id,"point":p,"height":pos.y,"yaw":yaw,"size":scale_factor})
		batch(id,pos,yaw,scale_factor)
		if tree:
			block(generated,pos+Vector3.UP*2,Vector3(0.52*scale_factor,4,0.52*scale_factor))
		else:
			block(generated,pos+Vector3.UP*0.27,Vector3(1.9,1.04,1.75)*scale_factor)
	if layout.size()<TREES+ROCKS:
		push_warning("Placement budget exhausted after slope, road, shore and spacing checks")
	for i in 5300:
		var p := Vector2(rng.randf_range(-119,119),rng.randf_range(-119,119))
		var flower := i<1700
		if flower:
			p = Vector2(rng.randf_range(40,105),rng.randf_range(-20,20))
		if i>=4300:
			p = Vector2(rng.randf_range(-111,-30),rng.randf_range(-18,18))
		# Keep blades and their wind displacement clear of the raised lookout.
		if absf(p.x)<6 and p.y>=-103 and p.y<=-93:
			continue
		if ground.shore(p)<14 or ground.road(p)<2.05 or (absf(p.x)<24 and absf(p.y)<15):
			continue
		var id := 7+int(absf(sin(p.x*0.13)+cos(p.y*0.2))*2)%4 if flower else 6
		batch(id,Vector3(p.x,ground.sample(p),p.y),rng.randf_range(0,TAU),rng.randf_range(0.7,1.4))
	# Keep detailed trees in 28 m tiles. Batch the much smaller silhouettes
	# over 3x3 tiles per species, retaining the source tile's LOD centre.
	var groups := {}
	for key: Vector3i in batches:
		var entries: Array = batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = entries.size()
		for i in entries.size():
			mm.set_instance_transform(i,entries[i])
		var view := MultiMeshInstance3D.new()
		view.multimesh = mm
		view.set_meta("flora_id",key.z)
		view.visibility_range_end = 36 if key.z<4 else (100 if key.z<6 else 42)
		if key.z<4:
			var group := Vector3i(floori(key.x/3.),floori(key.y/3.),key.z)
			if not groups.has(group):
				groups[group] = []
			var bounds: AABB = entries[0]*mm.mesh.get_aabb()
			for entry: Transform3D in entries:
				bounds = bounds.merge(entry*mm.mesh.get_aabb())
			# GLES stores custom channels in half precision. Use the exact
			# same representable centre for CPU and shader range decisions.
			var center := bounds.get_center().snapped(Vector3.ONE*.125)
			var extent := (bounds.size*4.).ceil()*.125+Vector3.ONE*.125
			view.custom_aabb = AABB(center-extent,extent*2.)
			for entry: Transform3D in entries:
				groups[group].append([entry,Color(center.x,center.y,center.z)])
		if key.z>=6:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		generated.add_child(view)
	for group: Vector3i in groups:
		var entries: Array = groups[group]
		var far := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = distant[group.z]
		mm.instance_count = entries.size()
		for i in entries.size():
			mm.set_instance_transform(i,entries[i][0])
			mm.set_instance_color(i,Color.WHITE)
			mm.set_instance_custom_data(i,entries[i][1])
		far.multimesh = mm
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		generated.add_child(far)

func batch(id: int,p: Vector3,yaw: float,factor: float) -> void:
	var key := Vector3i(floori(p.x/28),floori(p.z/28),id)
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*factor),p))

func navigable(p: Vector3) -> bool:
	if p.z>=129 and p.z<=159.5 and absf(p.x)<1.45 and p.y > -2.05:
		return true
	return ground.shore(Vector2(p.x,p.z)) >= -0.9
