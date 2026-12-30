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
	for near in [false,true]:
		current_scene.home()
		if near: current_scene.change_distance(-200)
		await frames(80)
		var samples := []
		var cloth := [bands("L",near),bands("R",near)]
		touch(stick+Vector2.UP*65,true,1)
		for t in 200:
			if t==126: touch(stick,false,1)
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
		assess(samples)
	quit(1 if failed else 0)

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

# Check actual forward carry at each wrist reversal. Measuring only the
# overall range also rewards a sleeve trailing too far behind the arm.
func forward_peaks(samples: Array, wrist: int) -> void:
	var hand := PackedFloat32Array()
	var tip := PackedFloat32Array()
	for s: Array in samples:
		hand.append(s[wrist]-s[25])
		tip.append(s[wrist+5]-s[25])
	var count := 0
	for i in range(28,101):
		if hand[i]<=hand[i-1] or hand[i]<hand[i+1]: continue
		var peak := i-3
		for k in range(i-2,i+9):
			if tip[k]>tip[peak]: peak = k
		print("Forward wrist tick, wrist/chest, tip/chest peak, lead at wrist, lead at tip (mm), lag ticks ",[i,hand[i]*1000.,tip[peak]*1000.,(tip[i]-hand[i])*1000.,(tip[peak]-hand[peak])*1000.,peak-i])
		check(tip[i]>hand[i] and tip[i]-hand[i]<.08,"tip sweeps ahead with the hand")
		check(peak>i and peak<=i+5 and tip[peak]-hand[peak]<.12,"short follow-through at reversal")
		count += 1
	check(count>=2,"multiple forward swings")

func assess(samples: Array) -> void:
	var hip := span(samples,4)
	print("X ranges m (pelvis/shoulders/head), chest roll degrees ",[hip,span(samples,6),span(samples,7),span(samples,9)])
	check(span(samples,2)<.001 and span(samples,3)<.001,"straight path and camera")
	check(hip>.03 and hip<.065 and span(samples,6)<.06 and span(samples,7)<hip and span(samples,9)<5.,"weight transfer without amplifying head travel")
	# Each wrist is followed by three (rig Z, elbow-local Z) pairs.
	for j in [11,18]:
		forward_peaks(samples,j)
		var lag := delay(samples,j)
		var wrist_span := span(samples,j,25,110)
		var sweep := span(samples,j+5,25,110)
		print("Rig Z wrist and tip spans m ",wrist_span," ",sweep)
		check(sweep>.9*wrist_span and sweep<1.3*wrist_span,"sweep carries through without whipping")
		var mid := span(samples,j+4)
		var tip := span(samples,j+6)
		print("Sleeve lag ticks, mid/tip travel relative to elbow m ",[lag,mid,tip])
		check(lag>=2 and lag<=8 and span(samples,j)>.28,"cloth follows a moving hand with delay")
		check(mid>.12 and mid>span(samples,j+2) and tip>mid and tip<.7,"distributed cloth bend")
		check(span(samples,j+6,132,153)>.01 and span(samples,j+6,185,200)<.003,"follow-through decays after stop")
