extends "res://tests/movement.gd"

# One wearer, same seam, same arm sweep. Observe the actual lower fabric
# through the four interpolated proxy influences on each shell face.
func sample(coat,patch:Array) -> Vector3:
	var p := Vector3.ZERO
	for item in patch:
		p+=coat.frames[item[0]]*item[1]*item[2]
	return p/patch.size()*8.

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(6)
	var actor = current_scene.model
	var coat = actor.coat
	var rig: Skeleton3D = actor.rig
	for near in [true,false]:
		actor.update_detail(2.9 if near else 4.5)
		var a: Array = coat.mesh.mesh.surface_get_arrays(0)
		check(a[0].size()==(23060 if near else 3816),"closed kosode partition")
		var patch := []
		var valid := true
		var mobile := 0
		for i in a[0].size():
			var p: Vector3 = a[0][i]
			var total := 0.
			var free := 0.
			for k in range(i*8,i*8+8):
				valid = valid and a[10][k]>=0 and a[10][k]<176 and a[11][k]>=0.
				total+=a[11][k]
				if a[10][k]>=80: free+=a[11][k]
				if p.x<-.18 and p.y<.66:
					patch.append([a[10][k],p,a[11][k]])
			valid = valid and absf(total-1.)<.0002
			if p.y<.66: valid = valid and free>.999
			if free>.999: mobile+=1
		print("FULLY FREE ",near," ",mobile," / ",a[0].size()," lower R ",patch.size()/8)
		check(valid and not patch.is_empty(),"normalized weights and independent tips")
		for hz: int in [30,60,90]:
			for hit in [false,true]:
				rig.reset_bone_poses()
				actor.tube.pos.clear()
				actor.tube.step(actor.motion,1./hz)
				coat.pos.clear()
				coat.contact=hit
				coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./hz)
				var pinned: PackedVector3Array = coat.pins.duplicate()
				var belt: Transform3D=coat.frames[0]
				var start := Vector3.ZERO
				var stable := true
				for tick in 4*hz+1:
					var t := float(tick)/hz
					var angle := .61*sin(TAU*clampf((t-1.)*.5,0.,1.))
					rig.set_bone_pose_rotation(rig.find_bone("ElbowR"),Quaternion(Vector3.RIGHT,angle))
					var hands: Array[Transform3D] = [rig.get_bone_global_pose(rig.find_bone("HandL")),rig.get_bone_global_pose(rig.find_bone("HandR"))]
					coat.solve(actor.tube,1./hz,belt,Transform3D.IDENTITY,false,hands)
					for k in coat.pos.size():
						stable = stable and coat.pos[k].is_finite() and coat.pos[k].distance_to(coat.rest[k])<.7
						if k%48<6: stable = stable and coat.pos[k].is_equal_approx(pinned[k/48*6+k%6])
					if tick==hz: start=sample(coat,patch)
					if tick in [hz*3/2,hz*5/2,4*hz]:
						var delta := sample(coat,patch)-start
						print("POCKET ",near," ",hz," ",hit," ",t," hand ",hands[1].origin.z," mm ",delta*1000.)
						if not hit or t==4.: check(delta.length()<.004,"contact off or settled")
						elif t<2.: check(delta.z<-.045,"pressure on free vertices")
						else: check(absf(delta.z)<.035,"no continued pull on retreat")
				check(stable,"seam and finite range")
	quit(1 if failed else 0)
