extends "res://tests/movement.gd"

# Use real render weights and both faces, independently of the old Hem joints.
func edge(tube, samples: Array) -> Vector2:
	var sum := Vector2.ZERO
	for side in 2:
		for row in samples[side]:
			var frame: Transform3D = tube.cloth_frames[row[0]]
			sum[side] += (frame*row[1]).z*row[2]
		sum[side] /= samples[side].size()/4.
	return sum

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var actor = current_scene.model
	var tube = actor.tube
	var rig: Skeleton3D = actor.rig
	var hip := rig.find_bone("ThighL")
	for near in [true,false]:
		actor.update_detail(2.8 if near else 4.55)
		var a: Array = tube.mesh.mesh.surface_get_arrays(0)
		check(a[0].size()==(7199 if near else 1007),"whole skirt")
		var valid := true
		var original: Mesh = actor.near_mesh[0] if near else actor.far_mesh[0]
		check(original.surface_get_array_index_len(0)+a[12].size()==3*(110785 if near else 13760),"partition preserved all triangles")
		var samples := [[],[]]
		for i in a[0].size():
			var p: Vector3 = a[0][i]
			var total := 0.
			for k in range(i*4,i*4+4):
				valid = valid and a[10][k]>=0 and a[10][k]<216 and a[11][k]>=0.
				total += a[11][k]
			valid = valid and absf(total-1.)<.0001
			if absf(p.y-.73)<.025 and p.x>.04 and absf(p.z)>.09:
				for k in range(i*4,i*4+4):
					samples[int(p.z>0)].append([a[10][k],p,a[11][k]])
		check(valid,"normalized tube-only influences")
		check(not samples[0].is_empty() and not samples[1].is_empty(),"both sides")
		for hz: int in [30,60,90]:
			for hit in [false,true]:
				rig.reset_bone_poses()
				tube.pos.clear()
				tube.leg_contact = hit
				var base := Vector2.ZERO
				for tick in 4*hz+1:
					var t := float(tick)/hz
					var angle := -.46*sin(TAU*clampf((t-1.)*.5,0.,1.))
					rig.set_bone_pose_rotation(hip,Quaternion(Vector3.RIGHT,angle))
					tube.step(actor.motion,1./hz)
					if tick==hz: base = edge(tube,samples)
					if tick in [hz*3/2,hz*5/2,4*hz]:
						var d := edge(tube,samples)-base
						print("TUBE SWEEP ",near," ",hz," ",hit," ",t," rear/front mm ",d*1000.)
						if not hit or tick==4*hz: check(d.length()<.004,"free or settled")
						elif t<2.: check(d.x<.035 and d.y>.06,"front pressure without rear drag")
						else: check(d.x<-.06 and d.y>-.035,"rear pressure without front drag")
	quit(1 if failed else 0)
