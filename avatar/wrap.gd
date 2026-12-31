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

const Profiles = preload("res://avatar/cloth/profile.gd")
var rest: PackedVector3Array
var material: Dictionary

func _init(profile: Profiles = null) -> void:
	var proxy: Dictionary = (profile if profile else Profiles.standard()).regions.wrap_and_ties
	rest = proxy.rest
	mobility = proxy.free
	material = proxy.material
	targets.resize(COUNT)
	for edge: Vector3 in proxy.links:
		link(int(edge.x),int(edge.y),edge.z)

func link(i:int,j:int,k:float) -> void:
	if mobility[i]+mobility[j]>0.:
		links.append(Vector4(i,j,rest[i].distance_to(rest[j]),k))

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

func step(tube,dt:float,move:Transform3D,reset:bool,frames:Array[Transform3D],wake:=Vector2.ZERO) -> void:
	var belt := frames[0]
	var spine := frames[1]
	var inv := belt.affine_inverse()
	var mass_inverse: float = 1./material.mass_ratio
	var wind_gain: float = material.wind_gain*mass_inverse
	var inertia: float = material.inertia_gain
	var damping: float = material.damping_per_s
	if reset:
		pos.resize(COUNT)
		last.resize(COUNT)
		old_h=0.
	for i in COUNT:
		var p:Vector3=rest[i]
		var f := smoothstep(1.155,1.304,p.y)
		targets[i]=(belt*p).lerp(spine*p,f)
		frames[FIRST+i]=Transform3D(belt.basis.slerp(spine.basis,f),Vector3.ZERO)
		if reset or not mobility[i]:
			pos[i]=targets[i]
			last[i]=pos[i]
		else:
			var drift := ((move*pos[i]-pos[i])*(.14*inertia)).limit_length(.027)
			pos[i]+=drift
			last[i]+=drift
	var sub := clampi(ceili(90.*dt),1,9)
	var h := clampf(dt/sub,.001,.012)
	for it in sub:
		for i in COUNT:
			if not mobility[i]: continue
			var d := (pos[i]-last[i])*(h/maxf(h*.25,old_h))
			last[i]=pos[i]
			var force := Vector3.DOWN*9.81+(targets[i]-pos[i])*((510. if i<N else 105.)*mass_inverse)
			if i<N:
				# Sleeve tension travels back into the underarm bias, not
				# the front overlap, collar or obi.
				var c := i%W
				var side := 0 if c>W/2 else 1
				var gap := absf(c-(15. if side==0 else 5.))
				if gap<3.:
					var load_z := wake[side]*(1.-gap/3.)*sin(PI*float(i/W)/(P.H-1))
					force+=spine.basis*Vector3((1. if side==0 else -1.)*absf(load_z)*22.,0.,load_z*40.)*wind_gain
			pos[i]+=d.limit_length(h*5.)*exp(-damping*h)+force*h*h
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
					var n:Vector3=frames[FIRST+i].basis*Vector3(rest[i].x+.012,0.,rest[i].z*1.6).normalized()
					var offset := (before-targets[i]).limit_length(.009*mobility[i])
					pos[i]=targets[i]+offset+n*maxf(0.,-.001-offset.dot(n))
				else:
					# One-way pressure from the front pleats, never a thigh weight.
					var p := inv*pos[i]
					# Sample in material coordinates. Looking up by deformed
					# height skips the lifted rows during a high knee.
					var row := clampf((1.006-rest[i].y)/.0375,0.,7.99)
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
					p.x=clampf(p.x,rest[i].x-slack,rest[i].x+slack)
					if row==0.: p.y=minf(p.y,rest[i].y+.012)
					p.z=maxf(p.z,rest[i].z+.014*lift+offset.z)
					p.y=maxf(p.y,rest[i].y-.009+offset.y)
					pos[i]=belt*p
				last[i]+=(pos[i]-before)*.86
		old_h=h
	sew(frames)
	separate(tube,dt,inv,frames,reset)
	for i in COUNT:
		frames[FIRST+i].origin=pos[i]-frames[FIRST+i].basis*rest[i]

# The shoulder seam is part of the continuous kosode mesh. Its two
# stitches per side share the panel nodes. Tension pulls the body panel,
# while the displacement of that panel travels back into the sleeve.
const STITCHES := P.STITCHES
var strain := PackedVector3Array()
var pressure := 0.

func sew(frames:Array[Transform3D]) -> void:
	strain.resize(4)
	for k in 4:
		var i:int=STITCHES[k]
		var arm := 23 if k<2 else 4
		var seam:Vector3=rest[i]
		var pull:Vector3=frames[arm]*seam-pos[i]
		strain[k]=pull.limit_length(.021)*.18
		var q := pos[i]
		pos[i]=targets[i]+(q+strain[k]-targets[i]).limit_length(.008)
		last[i]+=(pos[i]-q)*.87
	for side in 2:
		var offset := Vector3.ZERO
		for k in range(side*2,side*2+2):
			var i:int=STITCHES[k]
			offset+=pos[i]-targets[i]-strain[k]
		frames[23 if side==0 else 4].origin+=offset*.5

# Two material samples at the right underarm return. Estimate compression
# in belt space against the live side of the hakama, before applying the
# reaction to garment joints only. Never move the wearer's arm.
func separate(tube,dt:float,inv:Transform3D,frames:Array[Transform3D],reset:bool) -> void:
	var depth := 0.
	for p in [Vector3(-.174,.999,-.184),Vector3(-.268,.894,-.04)]:
		var a:Vector3=frames[22]*p
		var b:Vector3=frames[52]*p
		var q:Vector3=inv*(a*.59+b*.19+(frames[5]*p)*.22 if p.y>.95 else a*.28+b*.68+(frames[5]*p)*.04)
		var r := clampi(roundi((1.006-q.y)/.0375),1,8)
		var rail:Vector3=tube.pos[r*24+18]
		var proximity := (1.-smoothstep(.035,.135,absf(q.z-rail.z)))*smoothstep(.7,.82,q.y)*(1.-smoothstep(.965,1.045,q.y))
		depth=maxf(depth,clampf(q.x-rail.x+.021,0.,.036)*proximity)
	if reset: pressure=0.
	pressure=maxf(depth,pressure*exp(-32.*dt))
	var d := inv.basis.inverse().x*pressure
	frames[22].origin-=d*.78
	frames[52].origin-=d
	tube.return_load=pressure
