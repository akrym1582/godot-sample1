# Diagnostic only. Run from the repository root after importing with Godot.
extends "res://tests/turn_drape.gd"

class FreeSheet extends "res://avatar/sheet.gd":
	# Retain scabbard contact. Only leg capsule constraints are bypassed.
	func slide(i: int,a: Vector3,b: Vector3,r: float) -> void:
		if r!=Pattern.LEG and r!=Pattern.KNEE:
			super.slide(i,a,b,r)

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	actor = current_scene.model
	for near in [true,false]:
		actor.update_detail(2.8 if near else 4.55)
		var bands := hem_bands()
		for hz in [30,60,90]:
			for contact in ["free","guide","full"]:
				sweep(bands,near,hz,contact)
	quit(1 if failed else 0)

func sweep(patches: Dictionary, near: bool, hz: int, contact: String) -> void:
	var rig := actor.rig
	rig.reset_bone_poses()
	var m := actor.Motion.new(rig)
	m.pleat_drive = 1.
	if contact!="full":
		m.skirts = [FreeSheet.new("L"),FreeSheet.new("R")]
	var waist := bone("Pelvis")
	var hip := rig.find_bone("ThighL")
	var hem := rig.find_bone("HemL")
	var base := Vector2.ZERO
	for tick in 4*hz+1:
		var t := float(tick)/hz
		var angle := -.46*sin(TAU*clampf((t-1.)*.5,0.,1.))
		rig.set_bone_pose_rotation(hip,Quaternion(Vector3.RIGHT,angle))
		rig.reset_bone_pose(hem)
		# No gait, pelvis motion or additive swing. In the control arm
		# the leg is invisible to the guide and attachment calculation.
		# Restore its actual transform before skinning, preserving the
		# computed garment frame. Direct thigh weights remain measurable.
		if contact=="free": rig.reset_bone_pose(hip)
		m.pleats("L",1./hz)
		if contact=="free":
			var cloth := bone("HemL")
			rig.set_bone_pose_rotation(hip,Quaternion(Vector3.RIGHT,angle))
			rig.set_bone_global_pose(hem,cloth)
		var poses: Array[Transform3D] = []
		for k in rig.get_bone_count(): poses.append(rig.get_bone_global_pose(k))
		var pair := Vector2(centre(patches.L[0],poses).z,centre(patches.L[1],poses).z)
		if tick==hz: base = pair
		if tick in [hz*3/2,hz*5/2,4*hz]:
			var change := pair-base
			print("SWEEP ",near," ",hz," ",contact," ",t," knee z ",bone("KneeL").origin.z," back/front mm ",change*1000.)
			check(waist.is_equal_approx(bone("Pelvis")),"fixed belt")
			if contact=="free" or tick==4*hz:
				check(change.length()<.004,"no-contact hem or settled")
			elif t<2.:
				check(change.x<.035 and change.y>.06,"front pressure without rear drag")
			else:
				check(change.x<-.06 and change.y>-.035,"rear pressure without front drag")
