extends "res://tests/underarm_probe.gd"
## Isolated real posed thigh. Hold belt, other thigh, gear and sleeve load fixed.
class Meter extends "res://avatar/tube.gd":
	var left:=true
	var mode:="live"
	var neutral:=PackedVector4Array()
	var call_index:=0
	var direct:={}
	var depth:=0.
	func body(m,belt: Transform3D) -> void:
		super.body(m,belt)
		if neutral.is_empty(): neutral=(faces if left else other).duplicate()
		call_index=0
		direct.clear()
		depth=0.
	func project(i:int, plane: Vector4) -> void:
		var selected:bool=(call_index%2==0)==left
		call_index+=1
		if not selected:
			super.project(i,plane)
			return
		if mode=="off" or (mode=="no_rear" and sector(i)==1): return
		var before:=pos[i]
		super.project(i,neutral[i] if mode=="static" else plane)
		var gap:=before.distance_to(pos[i])
		if gap>.000001:
			direct[i]=true
			depth=maxf(depth,gap)
	func sector(i:int) -> int:
		return 0 if normals[i].z>.45 else (1 if normals[i].z<-.45 else 2)
	func measure() -> Array:
		var count:=[0,0,0]
		var contact:=[0,0,0]
		var hem_contact:=[0,0,0]
		var dz:=[0.,0.,0.]
		var dy:=[0.,0.,0.]
		var locked:=0.
		for i in W: locked=maxf(locked,pos[i].distance_to(rest[i]))
		for i in direct:
			contact[sector(i)]+=1
			if i>=N-W: hem_contact[sector(i)]+=1
		for i in range(N-W,N):
			var k:=sector(i)
			dz[k]+=pos[i].z*1000.
			dy[k]+=pos[i].y*1000.
			count[k]+=1
		return [dz[0]/count[0],dz[1]/count[1],dy[0]/count[0],dy[1]/count[1],
			contact[0],contact[1],contact[2],hem_contact[0],hem_contact[1],depth*1000.,locked]

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var game=start_game(Registry.default_model(),true)
	await frames(20)
	game.set_physics_process(false)
	var actor=game.model
	var m=actor.motion
	var space=m.pose_space
	var belt:Transform3D=space.get_bone_global_pose(m.ids.Pelvis)
	var out:=FileAccess.open(args[0],FileAccess.WRITE)
	out.store_line("side,mode,tick,deg,front_z_mm,rear_z_mm,front_y_mm,rear_y_mm,front_active,rear_active,side_active,front_hem_active,rear_hem_active,max_push_mm,pin_error_m")
	var capture:="--pictures" in args
	var eye: Camera3D
	if capture:
		eye=Camera3D.new()
		game.add_child(eye)
		eye.current=true
		eye.fov=32.
		root.size=Vector2i(640,480)
		game.controls.get_parent().modulate.a=0.
		RenderingServer.render_loop_enabled=false
	for side in ["L","R"]:
		for leg in ["L","R"]:
			space.set_bone_pose_rotation(m.ids["Thigh"+leg],Quaternion.IDENTITY)
			space.set_bone_pose_rotation(m.ids["Knee"+leg],Quaternion.IDENTITY)
		var cloths: Array[Meter]=[]
		for mode in ["live","static","off","no_rear"]:
			var tube:=Meter.new()
			tube.mode=mode
			tube.left=side=="L"
			tube.init(actor.cloth_profile)
			tube.return_load=actor.tube.return_load
			cloths.append(tube)
		var max_error:=0.
		var active:=0
		for tick in range(-60,181):
			var angle:=55.*(smoothstep(12.,54.,tick)-smoothstep(84.,126.,tick))
			space.set_bone_pose_rotation(m.ids["Thigh"+side],Quaternion(Vector3.RIGHT,-deg_to_rad(angle)))
			space.set_bone_pose_rotation(m.ids["Knee"+side],Quaternion(Vector3.RIGHT,deg_to_rad(angle)))
			assert(belt.is_equal_approx(space.get_bone_global_pose(m.ids.Pelvis)))
			for tube in cloths:
				tube.step(m,1./60.,0.)
				if tick<0: continue
				var row:=tube.measure()
				max_error=maxf(max_error,row[-1])
				if tube.mode=="live": active+=row[4]
				out.store_csv_line(PackedStringArray([side,tube.mode,tick,angle]+row))
				if capture and side=="L" and tube.mode in ["live","off"] and tick%3==0:
					for i in tube.N:
						actor.tube.set_bone_pose_position(i,tube.cloth_frames[i].origin)
						actor.tube.set_bone_pose_rotation(i,tube.cloth_frames[i].basis.get_rotation_quaternion())
					var aim:Vector3=actor.rig.global_transform*Vector3(0,.80,0)
					eye.global_position=aim+actor.rig.global_basis*Vector3(1.06,.18,1.39)
					eye.look_at(aim)
					eye.force_update_transform()
					await process_frame
					await process_frame
					RenderingServer.force_draw()
					root.get_texture().get_image().save_jpg(args[0]+".%s-%03d.jpg"%[tube.mode,tick/3],.93)
		check(active>0 and max_error<.000001,"front thigh contact and locked waist "+side)
		for tube in cloths: tube.free()
	out.close()
	quit(int(failed))
