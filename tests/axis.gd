extends "res://tests/posture.gd"

# Track a patch in each of three horizontal bands of the same rest mesh.
# Dominant influences may change with skinning. Compare the ordered rest
# identities of both the candidates and the actual samples before comparing runs.
func bands(side: String, near: bool) -> Array:
	var part := actor.meshes[0]
	var a := part.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var j: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var skin := part.skin
	var identity := [[],[],[]]
	var rows := [[],[],[]]
	for i in v.size():
		var band := -1
		if absf(v[i].y-.94)<.02: band = 0
		if absf(v[i].y-.80)<.02: band = 1
		if v[i].y<.62: band = 2
		if band<0 or String(skin.get_bind_name(j[4*i])) not in ["Elbow"+side,"Drape"+side,"Fold"+side,"Cuff"+side,"Rib"+side,"Leaf"+side]:
			continue
		identity[band].append([i,v[i]])
		var row := []
		for k in range(i*4,i*4+4):
			if w[k]>.0:
				row.append([actor.rig.find_bone(skin.get_bind_name(j[k])),skin.get_bind_pose(j[k])*v[i],w[k]])
		rows[band].append(row)
	for band in rows.size():
		var patch: Array = rows[band]
		check(patch.size()>10,"sleeve patch "+side+" "+str(patch.size()))
		var step := maxi(1,patch.size()/48)
		rows[band] = patch.slice(0,patch.size(),step)
		var items: Array = identity[band]
		var subset := items.slice(0,items.size(),step)
		print("PATCH ",["near" if near else "far",side,band,items.size(),subset.size(),fingerprint(items),fingerprint(subset)])
	return rows

func fingerprint(items: Array) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(items))
	return ctx.finish().hex_encode()

func centre(patch: Array, poses: Array[Transform3D]) -> Vector3:
	var total := Vector3.ZERO
	for row in patch:
		for b in row:
			total += (poses[b[0]]*b[1])*b[2]
	return total/maxi(1,patch.size())

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(24)
	actor = current_scene.model
	var hud: Control = current_scene.controls
	var stick: Vector2 = hud.center()
	for rate in [60,30,90]:
		Engine.physics_ticks_per_second = rate
		for near in [false,true]:
			await walk(stick,near,rate)
	quit(1 if failed else 0)

func walk(stick: Vector2, near: bool, rate: int) -> void:
	current_scene.home()
	if near: current_scene.change_distance(-200)
	await frames(roundi(rate*4./3.))
	var samples := []
	var cloth := [bands("L",near),bands("R",near)]
	touch(stick+Vector2.UP*65,true,1)
	for t in roundi(rate*10./3.):
		if t==roundi(rate*2.1): touch(stick,false,1)
		await physics_frame
		var poses: Array[Transform3D] = []
		for i in actor.rig.get_bone_count():
			poses.append(actor.rig.get_bone_global_pose(i))
		var shoulders := (bone("ArmL").origin+bone("ArmR").origin)*.5
		var sample := [int(near),t,current_scene.player.position.x,current_scene.camera.global_position.x,bone("Pelvis").origin.x,bone("Spine").origin.x,shoulders.x,bone("Head").origin.x]
		for k in ["Pelvis","Spine","Head"]:
			sample.append(rad_to_deg(bone(k).basis.get_euler().z))
		for slot in 2:
			var side := "L" if slot==0 else "R"
			var frame := bone("Elbow"+side).affine_inverse()
			sample.append(bone("Hand"+side).origin.z)
			for patch in cloth[slot]:
				var c := centre(patch,poses)
				sample.append(c.z)
				sample.append((frame*c).z)
		sample.append(shoulders.z)
		samples.append(sample)
		if "--trace" in OS.get_cmdline_user_args():
			print("AX ",JSON.stringify(sample))
	if rate==60: assess(samples)
	for wrist in [11,18]:
		reversals(samples,wrist,rate)

func span(samples: Array, column: int, first := 24, end := 124) -> float:
	var lo := INF
	var hi := -INF
	for i in range(first,end):
		lo = minf(lo,samples[i][column])
		hi = maxf(hi,samples[i][column])
	return hi-lo

# Signed displacement lag in ticks, normalized for hand and cloth travel.
func delay(samples: Array, wrist: int) -> int:
	var peak := -INF
	var best := 0
	for offset in range(-8,10):
		var sum := Vector2.ZERO
		var squares := Vector2.ZERO
		var cross := 0.
		for i in range(24,104):
			var v := Vector2(samples[i][wrist],samples[i+offset][wrist+5])
			sum += v
			squares += v*v
			cross += v.x*v.y
		var variance := squares-sum*sum/80.
		var r := (cross-sum.x*sum.y/80.)/sqrt(maxf(1.e-12,variance.x*variance.y))
		if r>peak:
			best = offset
			peak = r
	return best

# Z points forward. Measure the same patch against the shoulder midpoint
# at both wrist reversals, then find the local cloth extremum on each side.
func reversals(samples: Array, wrist: int, rate: int) -> void:
	var hand := PackedFloat32Array()
	var tip := PackedFloat32Array()
	for s: Array in samples:
		hand.append(s[wrist]-s[25])
		tip.append(s[wrist+5]-s[25])
	# Limit the actual motion, independent of the arm length. A large
	# range can be smooth, and a short stroke can still snap.
	var fastest := 0.
	var largest_change := 0.
	for i in range(roundi(.42*rate),roundi(1.83*rate)):
		fastest = maxf(fastest,absf(tip[i]-tip[i-1])*rate)
		largest_change = maxf(largest_change,absf(tip[i]+tip[i-2]-2.*tip[i-1]))
	print("Peak tip speed m/s and second difference m ",fastest," ",largest_change)
	check(fastest<4.4,"bounded sleeve speed")
	if rate==60: check(largest_change<.017,"no sharp snap at reversal")
	for direction in [1,-1]:
		var count := 0
		var window := ceili(.13*rate)
		for i in range(roundi(.47*rate),roundi(1.83*rate)):
			if direction*(hand[i]-hand[i-1])<=0. or direction*(hand[i]-hand[i+1])<0.: continue
			var peak := i-window
			for k in range(i-window+1,i+window+1):
				if direction*(tip[k]-tip[peak])>0.: peak = k
			var lead := tip[i]-hand[i]
			var carry := tip[peak]-hand[peak]
			var lag := float(peak-i)/rate
			print("Reversal Hz/wrist/dir/tick, wrist/chest, tip/chest, lead at wrist and tip (mm), lag ms ",[rate,wrist,direction,i,hand[i]*1000.,tip[peak]*1000.,lead*1000.,carry*1000.,lag*1000.])
			if direction>0:
				check(lead>0. and lead<.08 and carry<.12,"forward carry")
			else:
				check(lead<-.045 and lead>-.15 and carry>-.2,"controlled rear carry")
			check(lag>0. and lag<=5./60.,"brief delayed reversal")
			count += 1
		check(count>=2,"multiple reversals")
	check(span(samples,wrist+6,roundi(3.*rate),samples.size())<.003,"sleeve at rest")

func assess(samples: Array) -> void:
	var hip := span(samples,4)
	print("X ranges m (pelvis/shoulders/head), chest roll degrees ",[hip,span(samples,6),span(samples,7),span(samples,9)])
	check(span(samples,2)<.001 and span(samples,3)<.001,"straight path and camera")
	check(hip>.03 and hip<.065 and span(samples,6)<.06 and span(samples,7)<hip and span(samples,9)<5.,"weight transfer without amplifying head travel")
	# Each wrist is followed by three (rig Z, elbow-local Z) pairs.
	for j in [11,18]:
		var lag := delay(samples,j)
		var wrist_span := span(samples,j,25,110)
		var sweep := span(samples,j+5,25,110)
		print("Rig Z wrist and tip spans m ",wrist_span," ",sweep)
		check(sweep>wrist_span,"tip travels farther than wrist")
		# A wide stroke can hide a constant forward or backward bias.
		var rear := INF
		var front := -INF
		for i in range(25,110):
			var extent: float = samples[i][j+5]-samples[i][25]
			rear = minf(rear,extent)
			front = maxf(front,extent)
		print("Signed sleeve peaks mm ",j," ",rear*1000.," ",front*1000.)
		check(front>(.39 if j==11 else .27) and rear<(-.15 if j==11 else -.33),"both ends of arm swing preserved")
		var mid := span(samples,j+4)
		var tip := span(samples,j+6)
		print("Sleeve lag ticks, mid/tip travel relative to elbow m ",[lag,mid,tip])
		check(lag>=2 and lag<=8 and span(samples,j)>.28,"cloth follows a moving hand with delay")
		check(mid>.12 and mid>span(samples,j+2) and tip>mid and tip<.7,"distributed cloth bend")
		check(span(samples,j+6,132,153)>.01 and span(samples,j+6,185,200)<.003,"follow-through decays after stop")
