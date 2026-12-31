extends "res://tests/movement.gd"

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(8)
	var actor = current_scene.model
	var coat = actor.coat
	var wrap = coat.garment
	for near in [false,true]:
		actor.update_detail(2.9 if near else 4.5)
		var a: Array = coat.mesh.mesh.surface_get_arrays(0)
		var valid:bool= a[0].size()==(44793 if near else 6132)
		var panel := 0
		var ends := 0
		for i in a[0].size():
			var total := 0.
			var tie := 0.
			var bodice := 0.
			for k in range(i*8,i*8+8):
				var id:int=a[10][k]
				var weight:float=a[11][k]
				valid = valid and id>=0 and id<coat.frames.size() and weight>=0.
				total+=weight
				if id>=323 and id<coat.GUSSET: tie+=weight
				elif id>=176 and id<323: bodice+=weight
			valid = valid and absf(total-1.)<.0002
			if tie>0.:
				valid = valid and tie>.999
				ends+=1
			if bodice>.999: panel+=1
		print("WRAP ",near," full panel ",panel," ends ",ends)
		check(valid and ends==(1084 if near else 64) and panel>50,"garment partition and tie independence")
	for hz in [30,60,90]:
		var stable := true
		var peak := 0.
		var start := Vector3.ZERO
		for tick in hz*4:
			var walk:bool=tick>=hz and tick<hz*2
			actor.animate(1./hz,current_scene.walk_speed if walk else 0.,0.,true,Vector3.UP,0.)
			for i in wrap.COUNT:
				var distance:float=wrap.pos[i].distance_to(wrap.targets[i])
				stable = stable and is_finite(distance)
				if wrap.mobility[i]==0.: stable = stable and distance<.00001
				if i<wrap.N: stable = stable and distance<.00901
				else: stable = stable and distance<.55
			var hem:Vector3=wrap.pos[-1]-wrap.targets[-1]
			if tick==hz-1: start=hem
			if walk: peak=maxf(peak,hem.distance_to(start))
			if tick==hz*4-1:
				print("TIE ",hz," peak ",peak," settle ",hem.distance_to(start))
				check(peak>.01 and hem.distance_to(start)<.01,"skirt pressure and recovery")
		check(stable,"fixed seam and bounded free rows")
	# Synthetic abduction, keeping the same imported rig and material.
	# Check exchange at the seam without feeding a correction to the arm.
	current_scene.set_physics_process(false)
	current_scene.set_process(false)
	var rig:Skeleton3D=actor.rig
	var arm:=int(actor.motion.ids.ArmR)
	var belt_stable:=true
	var seam_peak:=0.
	var support_peak:=0.
	var reaction:=0.
	rig.reset_bone_poses()
	coat.pos.clear()
	actor.tube.pos.clear()
	for i in 121:
		var angle:=sin(PI*i/120.)*.83
		var rotation:=Quaternion(Vector3.FORWARD,angle)
		actor.motion.pose_space.set_bone_pose_rotation(arm,rotation)
		actor.tube.step(actor.motion,1./60.)
		coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./60.)
		var raw:Transform3D=rig.get_bone_global_pose(arm)*rig.get_bone_global_rest(arm).affine_inverse()
		support_peak=maxf(support_peak,raw.origin.distance_to(coat.frames[4].origin))
		reaction=maxf(reaction,actor.tube.return_load)
		for index in wrap.STITCHES:
			seam_peak=maxf(seam_peak,wrap.pos[index].distance_to(wrap.targets[index]))
		for j in wrap.W:
			belt_stable=belt_stable and wrap.pos[j].distance_to(wrap.targets[j])<.00001
		belt_stable=belt_stable and actor.motion.pose_space.get_bone_pose_rotation(arm).is_equal_approx(rotation)
		if "--inspect" in OS.get_cmdline_user_args() and i in [0,30,60,90,120]:
			var eye:=Camera3D.new()
			current_scene.add_child(eye)
			eye.current=true
			eye.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
			eye.fov=43.
			var center:Vector3=current_scene.player.position+Vector3.UP*1.14
			eye.position=center+Vector3(.48,.06,-1.68)
			eye.look_at(center)
			eye.force_update_transform()
			await process_frame
			await process_frame
			RenderingServer.force_draw(false,1./60.)
			root.get_texture().get_image().save_jpg("res://build/shoulder%d.jpg"%i,.96)
			eye.free()
	print("SEAM mm ",seam_peak*1000.," support ",support_peak*1000.," pressure ",reaction*1000.)
	check(belt_stable and seam_peak>.0005 and seam_peak<.0091,"shoulder load without changing waist or arm")
	check(support_peak>.0001 and support_peak<.012,"fabric support receives panel displacement")
	# A static material probe enters, then leaves the pleat rail.
	var samples:Array[Transform3D]=[]
	samples.resize(coat.frames.size())
	samples.fill(Transform3D.IDENTITY)
	for row in actor.tube.H:
		actor.tube.pos[row*24+18]=Vector3(-.29,.9,-.04)
	wrap.separate(actor.tube,1./60.,Transform3D.IDENTITY,samples,true)
	var compressed:float=actor.tube.return_load
	check(compressed>.01 and samples[52].origin.x<-.01 and samples[5].origin==Vector3.ZERO,"reaction confined to cloth")
	for row in actor.tube.H:
		actor.tube.pos[row*24+18]=Vector3.ZERO
	for i in 20:
		samples.fill(Transform3D.IDENTITY)
		wrap.separate(actor.tube,1./60.,Transform3D.IDENTITY,samples,false)
	check(actor.tube.return_load<.00001,"cloth releases without adhesion")
	for hz in [30,60,90]:
		check_air(actor,hz)
		check_bag(actor,hz)
		check_cuff(actor,hz)
	quit(1 if failed else 0)

# Replay identical static bones, so a raised foot cannot masquerade as lift.
func check_air(actor,hz:int) -> void:
	var tube=actor.tube
	var width:int=tube.W
	actor.rig.reset_bone_poses()
	tube.pos.clear()
	for i in hz: tube.step(actor.motion,1./hz)
	var still:PackedVector3Array=tube.pos.duplicate()
	var lift:=0.
	var spread:=0.
	var settled:=0.
	var fixed:=true
	for i in hz*2:
		var t:=float(i)/hz
		var down:=minf(t*21.,7.) if t<.4 else 0.
		tube.step(actor.motion,1./hz,down)
		var y:=0.
		var r:=0.
		for k in width:
			fixed=fixed and tube.pos[k]==still[k]
			var a:Vector3=still[-1-k]
			var b:Vector3=tube.pos[-1-k]
			y+=(b.y-a.y)/width
			r+=(Vector2(b.x,b.z).length()-Vector2(a.x,a.z).length())/width
			if t>1.8: settled=maxf(settled,a.distance_to(b))
		lift=maxf(y,lift)
		spread=maxf(r,spread)
	print("DRAFT ",hz," y ",lift," radial ",spread," recovery ",settled)
	check(fixed and lift>.005 and lift<.08 and spread>.002 and settled<.002,"waist pins, flare and settle")

func check_bag(actor,hz:int) -> void:
	var coat=actor.coat
	var rig:Skeleton3D=actor.rig
	rig.reset_bone_poses()
	coat.pos.clear()
	var arm:=int(actor.motion.ids.ArmR)
	var previous:=0.
	var tracked:int=coat.PANEL*2-1-4
	for angle in [0.,.48,1.26,0.]:
		actor.motion.pose_space.set_bone_pose_rotation(arm,Quaternion(Vector3.FORWARD,angle))
		for i in hz:
			actor.tube.step(actor.motion,1./hz)
			coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./hz)
		var joint:int=coat.GUSSET+(4*3+2)*coat.C+4
		var point:Vector3=coat.rail[coat.C+4]+Vector3.RIGHT*.069
		var sag:float=(coat.frames[5]*point-coat.frames[joint]*point).y
		if angle>1.:
			var fabric=coat.shell
			var stable:bool=fabric.collisions>0
			var front:=0.
			var back:=0.
			for i in fabric.x.size():
				var delta:Vector3=fabric.x[i]-fabric.guide[i]
				stable=stable and delta.is_finite() and delta.length()<.24
				if i%fabric.COUNT<fabric.H:
					stable=stable and delta.length()<.00001
				elif i>=fabric.COUNT:
					if i%fabric.H==1: front-=delta.y
					if i%fabric.H==7: back-=delta.y
			print("SHELL ",hz," mean side drop ",front/8.," ",back/8.," contacts ",fabric.collisions)
			check(stable and minf(front,back)>.08,"sewn shoulder with contact-supported crown and two hanging faces")
		var steady:bool=coat.net[tracked].distance_to(coat.memory[tracked])<.001
		print("BAG ",hz," ",angle," ",sag," settled ",steady," err ",coat.net[tracked].distance_to(coat.memory[tracked]))
		for i in coat.net.size():
			steady=steady and coat.net[i].is_finite()
			if i%coat.PANEL>=coat.C:
				steady=steady and coat.net[i].distance_to(coat.net[i-coat.C])<.25
		check(steady and (sag<.002 if angle==0. else sag>previous+.03),"elbow drop follows lateral reach and settles")
		previous=sag

	# A free interior point must not inherit an instantaneous seam shift.
	coat.net[tracked].z+=.023
	coat.memory[tracked]=coat.net[tracked]
	var start:Vector3=coat.net[tracked]
	coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./hz)
	var diff:float=start.distance_to(coat.net[tracked])
	check(diff>.0001 and diff<.08,"free underarm reacts to a local impulse")

func check_cuff(actor,hz:int) -> void:
	var coat=actor.coat
	var ring=coat.cuff_ring
	var rig:Skeleton3D=actor.rig
	rig.reset_bone_poses()
	var arm:=int(actor.motion.ids.ArmR)
	var hand:=int(actor.motion.ids.HandR)
	coat.pos.clear()
	var valid:=true
	var supported:=false
	var loose:=false
	var drop:=0.
	var settle:=0.
	var prior:PackedVector3Array
	for i in hz*2:
		var time:=float(i)/hz
		actor.motion.pose_space.set_bone_pose_rotation(arm,Quaternion(Vector3.FORWARD,1.26*smoothstep(0.,.4,time)))
		var bend:=.54*(smoothstep(.45,.7,time)-2.*smoothstep(.7,1.,time)+smoothstep(1.,1.25,time))
		actor.motion.pose_space.set_bone_pose_rotation(hand,Quaternion(Vector3.RIGHT,bend))
		actor.tube.step(actor.motion,1./hz)
		coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./hz)
		var mean:=0.
		for k in range(ring.N,2*ring.N):
			var p:Vector3=ring.points[k]
			var shift:Vector3=p-coat.frames[5]*ring.base[k]
			valid=valid and p.is_finite() and shift.length()<.06
			mean-=shift.y/ring.N
			if time>1.85:
				supported=supported or ring.hit[k]>0
				loose=loose or ring.hit[k]==0
				settle=maxf(settle,p.distance_to(prior[k]))
		prior=ring.points.duplicate()
		drop=mean
	print("RIM ",hz," drop ",drop," settle ",settle," contact ",supported," slack ",loose)
	check(valid and supported and loose and drop>.003 and settle<.001,"rim rests on arm with free lower arc")
	# Inspect the raised crest beyond the opening. A free edge with a
	# rigidly skinned facing still produces a standing corner here.
	var crest:=Vector3(-.364,1.048,.001)
	var bones:=PackedInt32Array([5,0,0,0,0,0,0,0])
	var weights:=PackedFloat32Array([1,0,0,0,0,0,0,0])
	ring.bind_vertex(crest,bones,weights,0)
	var point:=Vector3.ZERO
	for slot in 8:
		point+=(coat.frames[bones[slot]]*crest)*weights[slot]
	var above:float=point.y-(coat.frames[5]*ring.WRIST[1]).y
	print("FACING ",hz," height ",above)
	check(above>.030 and above<.060,"gravity lowers facing onto raised forearm")
	# Probe the actual stitched end in both rendered meshes. It used to
	# extend out beneath the fingers even after the hand stopped rolling.
	for skin in coat.skins:
		var arr:Array=skin.surface_get_arrays(0)
		var rest:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var nearest:=0
		var target:=Vector3(-.344,.851,-.065)
		for i in rest.size():
			if rest[i].distance_squared_to(target)<rest[nearest].distance_squared_to(target):
				nearest=i
		var tip:=Vector3.ZERO
		for i in range(8*nearest,8*nearest+8):
			tip+=(coat.frames[arr[Mesh.ARRAY_BONES][i]]*rest[nearest])*arr[Mesh.ARRAY_WEIGHTS][i]
		var offset:Vector3=tip-coat.frames[5]*ring.WRIST[1]
		print("LIP ",hz," ",rest[nearest]," offset ",offset)
		check(rest[nearest].distance_to(target)<.025 and offset.y<-.054 and absf(offset.x)<.055,"free lip falls below wrist in both LODs")
	# Isolate wrist roll, then pronation. The rim must not rotate like
	# a rigid extension of the hand while the centreline is stationary.
	var elbow:=int(actor.motion.ids.ElbowR)
	var axis:Vector3=(actor.motion.rest.HandR-actor.motion.rest.ElbowR).normalized()
	for only_hand in [true,false]:
		var initial:=Vector3.ZERO
		var palm:=Vector3.ZERO
		var arc:=0.
		var turn:=0.
		for tick in hz:
			var twist:=.94*cos(PI*smoothstep(.05,.80,float(tick)/hz))
			actor.motion.pose_space.set_bone_pose_rotation(hand,Quaternion(Vector3.DOWN,twist) if only_hand else Quaternion.IDENTITY)
			actor.motion.pose_space.set_bone_pose_rotation(elbow,Quaternion.IDENTITY if only_hand else Quaternion(axis,twist))
			actor.tube.step(actor.motion,1./hz)
			coat.step(actor.motion,actor.tube,actor.meshes[0].skin,1./hz)
			var edge:=Vector3.ZERO
			for k in [12,18]:
				edge+=(coat.frames[ring.START+k]*ring.base[k])*(1. if k==12 else -1.)
			var normal: Vector3 = actor.motion.pose_space.get_bone_global_pose(hand).basis.z
			if tick==int(hz*.15):
				initial=edge
				palm=normal
			if tick==hz-1:
				arc=initial.angle_to(edge)
				turn=palm.angle_to(normal)
		print("TWIST ",hz," hand only ",only_hand," palm ",rad_to_deg(turn)," edge ",rad_to_deg(arc))
		check(turn>1.6 and arc<.23,"hand rotates freely inside cuff")
