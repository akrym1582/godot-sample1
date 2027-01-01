extends RefCounted
## Desktop-only stock SoftBody3D comparison. One shared hidden material mesh,
## two disconnected sleeves. All visible geometry remains on the dress.
const LAYER := 1 << 26
var initialized := false
var native := "--native-sleeve" in OS.get_cmdline_user_args()
var solver: RefCounted
var segments := PackedVector3Array()
var material := PackedVector3Array()
var index := PackedInt32Array()
var weights := PackedFloat32Array()
var body: SoftBody3D
var capsules: Array[AnimatableBody3D] = []
var shapes: Array[CapsuleShape3D] = []
var last_world := Transform3D.IDENTITY
var last_velocity := Vector3.ZERO
var pin_error := 0.
var expected := PackedVector3Array()
var pins := PackedInt32Array()

func attach(host: Node3D, points: PackedVector3Array, triangles: PackedInt32Array,
		mobility: PackedFloat32Array) -> void:
	initialized=true
	if native:
		assert(ClassDB.class_exists("SleeveJolt"),"Build and load the optional local study extension first")
		material=points
		index=triangles
		weights=mobility
		segments.resize(14)
		for i in weights.size():
			if weights[i]==0.: pins.append(i)
		return
	assert(ProjectSettings.get_setting("physics/3d/physics_engine")=="Jolt Physics","Select the Jolt backend for this test")
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=points
	data[Mesh.ARRAY_INDEX]=triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	body=SoftBody3D.new()
	body.top_level=true
	body.layers=0
	body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.collision_layer=LAYER
	body.collision_mask=LAYER
	body.ray_pickable=false
	body.total_mass=.52
	body.linear_stiffness=1.
	body.simulation_precision=24
	body.damping_coefficient=.12
	body.mesh=mesh
	host.add_child(body)
	for i in mobility.size():
		if mobility[i]==0.:
			body.set_point_pinned(i,true)
			pins.append(i)
	print("BACKEND ",ProjectSettings.get_setting("physics/3d/physics_engine")," stiffness ",body.linear_stiffness)
	print("SOFT STUDY sites ",body.get_point_count()," pins ",pins.size()," precision ",body.simulation_precision)
	for radius in [.060,.047,.044,.060,.047,.044,.148]:
		var collider := AnimatableBody3D.new()
		collider.top_level=true
		collider.sync_to_physics=false
		collider.collision_layer=LAYER
		collider.collision_mask=LAYER
		collider.input_ray_pickable=false
		var node := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius=radius
		node.shape=shape
		collider.add_child(node)
		host.add_child(collider)
		capsules.append(collider)
		shapes.append(shape)

func capsule(i: int, a: Vector3, b: Vector3) -> void:
	if native:
		segments[2*i]=a
		segments[2*i+1]=b
		return
	var dir := b-a
	var up := dir.normalized()
	if up==Vector3.ZERO: up=Vector3.UP
	var h := dir.length()+2.*shapes[i].radius
	if absf(shapes[i].height-h)>.001: shapes[i].height=h
	capsules[i].global_transform=Transform3D(Basis(Quaternion(Vector3.UP,up)),(a+b)*.5)

func transfer(world: Transform3D, points: PackedVector3Array, goals: PackedVector3Array, reset: bool, velocity: Vector3, dt: float) -> void:
	if native:
		if reset:
			solver=ClassDB.instantiate("SleeveJolt")
			if "--native-rates" in OS.get_cmdline_user_args(): solver.call("use_rates")
			if "--native-folds" in OS.get_cmdline_user_args(): solver.call("use_folds")
			var ready: bool=solver.call("prepare",material,index,weights,world*points)
			assert(ready)
			last_velocity=velocity
		var solved: PackedVector3Array=solver.call("advance",world*goals,segments,last_velocity-velocity,dt)
		assert(solved.size()==points.size())
		var local := world.affine_inverse()
		for i in points.size(): points[i]=local*solved[i]
		for i in pins: pin_error=maxf(pin_error,points[i].distance_to(goals[i]))
		last_velocity=velocity
		return
	var rid := body.get_physics_rid()
	var inv := last_world.affine_inverse()
	if reset:
		for i in points.size():
			PhysicsServer3D.soft_body_move_point(rid,i,world*points[i])
	else:
		for i in points.size():
			points[i]=inv*body.get_point_transform(i)
		body.apply_central_impulse((last_velocity-velocity)*body.total_mass)
	last_velocity=velocity
	last_world=world
	if reset: expected.resize(points.size())
	for i in pins:
		if reset: points[i]=goals[i]
		else: pin_error=maxf(pin_error,points[i].distance_to(expected[i]))
		expected[i]=goals[i]
		PhysicsServer3D.soft_body_move_point(rid,i,world*goals[i])
