extends RefCounted
# One open panel from the outer left okumi to the inner right, through
# the centre back. Two loose himo ends have their own top pins.
const P = preload("res://avatar/wrap_pattern.gd")
const W := P.W
const N := W*P.H
const COUNT := N+2*P.T
const FIRST := 176
var pos := PackedVector3Array()
var last := PackedVector3Array()
var links := PackedVector4Array()
var mobility := PackedFloat32Array()
var targets := PackedVector3Array()
var old_h := 0.

func _init() -> void:
	targets.resize(COUNT)
	for i in COUNT:
		if i>=N:
			var t := (i-N)%P.T
			mobility.append(0. if t==0 else 1.)
			if t: link(i,i-1,.94)
			if t>1: link(i,i-2,.36)
			continue
		var c := i%W
		var r := i/W
		mobility.append(0. if r==0 or r==P.H-1 else (.33 if c==0 or c==W-1 else 1.))
		if r: link(i,i-W,.84)
		if c: link(i,i-1,.73)
		if r and c:
			link(i,i-W-1,.38)
			link(i-1,i-W,.38)
		if r>1: link(i,i-W*2,.25)
		if c>1: link(i,i-2,.25)

func link(i:int,j:int,k:float) -> void:
	if mobility[i]+mobility[j]>0.:
		links.append(Vector4(i,j,P.REST[i].distance_to(P.REST[j]),k))

func coordinate(p:Vector3,role:int) -> Vector4:
	if role==P.TIE_L or role==P.TIE_R:
		var length := .393 if role==P.TIE_L else .299
		return Vector4(clampf((1.147-p.y)/length,0.,1.)*(P.T-1),0.,1.,N+(role-P.TIE_L)*P.T)
	if role not in [P.BODY,P.COLLAR,P.UNDER]: return Vector4.ZERO
	var v := clampf((p.y-1.152)/.296,0.,1.)
	var edge := -.88+1.32*v
	var angle := atan2((p.x+.012)/.14,(p.z-.004)/.10)
	if angle<minf(0.,edge) or (role==P.UNDER and angle<maxf(0.,-edge)): angle+=TAU
	var u := clampf((angle-edge)/(TAU-2.*edge),0.,1.)
	var free := (1.-smoothstep(.086,.158,absf(p.x+.012)))*smoothstep(1.13,1.20,p.y)*(1.-smoothstep(1.375,1.46,p.y))
	return Vector4(u*(W-1),v*(P.H-1),free,0.)

func step(tube,dt:float,move:Transform3D,reset:bool,frames:Array[Transform3D]) -> void:
	var belt := frames[0]
	var spine := frames[1]
	var inv := belt.affine_inverse()
	if reset:
		pos.resize(COUNT)
		last.resize(COUNT)
		old_h=0.
	for i in COUNT:
		var p:Vector3=P.REST[i]
		var f := smoothstep(1.155,1.304,p.y)
		targets[i]=(belt*p).lerp(spine*p,f)
		frames[FIRST+i]=Transform3D(belt.basis.slerp(spine.basis,f),Vector3.ZERO)
		if reset or not mobility[i]:
			pos[i]=targets[i]
			last[i]=pos[i]
		else:
			var drift := ((move*pos[i]-pos[i])*.14).limit_length(.027)
			pos[i]+=drift
			last[i]+=drift
	var sub := clampi(ceili(90.*dt),1,9)
	var h := clampf(dt/sub,.001,.012)
	for it in sub:
		for i in COUNT:
			if not mobility[i]: continue
			var d := (pos[i]-last[i])*(h/maxf(h*.25,old_h))
			last[i]=pos[i]
			var force := Vector3.DOWN*9.81+(targets[i]-pos[i])*(510. if i<N else 105.)
			pos[i]+=d.limit_length(h*5.)*exp(-15.*h)+force*h*h
		for repeat in 2:
			for e in links:
				var a := int(e.x)
				var b := int(e.y)
				var d := pos[b]-pos[a]
				d*=(1.-e.z/maxf(d.length(),.00001))*e.w/(mobility[a]+mobility[b])
				pos[a]+=d*mobility[a]
				pos[b]-=d*mobility[b]
			for i in COUNT:
				if not mobility[i]: continue
				var before := pos[i]
				if i<N:
					# Fitted shell. Limit inward travel against the rib cage
					# and keep the two neckline edges inside their seam allowance.
					var n:Vector3=frames[FIRST+i].basis*Vector3(P.REST[i].x+.012,0.,P.REST[i].z*1.6).normalized()
					var offset := (before-targets[i]).limit_length(.009*mobility[i])
					pos[i]=targets[i]+offset+n*maxf(0.,-.001-offset.dot(n))
				else:
					# One-way pressure from the front pleats, never a thigh weight.
					var p := inv*pos[i]
					# Sample in material coordinates. Looking up by deformed
					# height skips the lifted rows during a high knee.
					var row := clampf((1.006-P.REST[i].y)/.0375,0.,7.99)
					var r := int(row)
					var offset := Vector3.ZERO
					for c in range(1,4):
						var id := 24*r+(c if i<N+P.T else 24-c)
						var a:Vector3=tube.pos[id]-tube.rest[id]
						var b:Vector3=tube.pos[id+24]-tube.rest[id+24]
						offset=offset.max(a.lerp(b,row-r))
					var lift := smoothstep(.0,2.5,row)
					# Knot and guard channel the tape before it clears the belt.
					var slack := .009+.038*lift
					p.x=clampf(p.x,P.REST[i].x-slack,P.REST[i].x+slack)
					if row==0.: p.y=minf(p.y,P.REST[i].y+.012)
					p.z=maxf(p.z,P.REST[i].z+.014*lift+offset.z)
					p.y=maxf(p.y,P.REST[i].y-.009+offset.y)
					pos[i]=belt*p
				last[i]+=(pos[i]-before)*.86
		old_h=h
	for i in COUNT:
		frames[FIRST+i].origin=pos[i]-frames[FIRST+i].basis*P.REST[i]
