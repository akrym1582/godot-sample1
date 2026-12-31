extends "res://tests/movement.gd"
const Preview := preload("res://preview/android_traveler.gd")

func run() -> void:
	var scene := preload("res://main.tscn").instantiate()
	scene.model.free()
	var actor := Preview.new()
	scene.model = actor
	change_scene_to_node(scene)
	await scene_changed
	await frames(8)
	check(actor.rig!=null and actor.rig.get_bone_count()==91,"packaged 91-bone Traveler")
	if failed:
		quit(1)
		return
	var stick: Vector2 = scene.controls.center()+Vector2.UP*54
	touch(stick,true,1)
	await frames(10)
	scene.set_process(false) # Control the distance of the camera probe below.
	actor.active_joint = "Jaw"
	actor.joint_angle = -deg_to_rad(5.)
	actor.elapsed = 1.8
	await frames(1)
	var jaw := actor.rig.find_bone("Jaw")
	var rest := actor.rig.get_bone_rest(jaw).basis.get_rotation_quaternion()
	var pose := actor.rig.get_bone_pose_rotation(jaw)
	var face := actor.meshes[3]
	var blink := face.get_blend_shape_value(0)
	var skin := actor.meshes[2].skin
	var position_before: Vector3 = scene.player.position
	check(blink>.9 and rad_to_deg(pose.angle_to(rest))>4., "walking with active Blink and Jaw")
	for row in [[3.36,false],[3.34,true],[3.64,true],[3.66,false]]:
		actor.update_detail(row[0])
		check(actor.close==row[1] and actor.meshes[2].skin==skin
			and face.get_blend_shape_value(0)==blink
			and actor.rig.get_bone_pose_rotation(jaw).is_equal_approx(pose), "LOD %.2f m during walk, retains Skin, Blink and Jaw" % row[0])
	await frames(5)
	check(scene.player.position.distance_to(position_before)>.05,"continuous walk after switches")
	touch(stick,false,1)
	quit(int(failed))
