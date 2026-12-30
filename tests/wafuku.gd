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
				valid = valid and id>=0 and id<337 and weight>=0.
				total+=weight
				if id>=323: tie+=weight
				elif id>=176: bodice+=weight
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
			actor.animate(1./hz,2.15 if walk else 0.,0.,true,Vector3.UP,0.)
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
	quit(1 if failed else 0)
