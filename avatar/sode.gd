extends RefCounted
# Open strip over the arm. Across each section the two faces share
# one crown. The first section meets the shoulder seam.
const W:=9
const H:=9
const MID:=4
const COUNT:=W*H
const SOURCES:=[23,24,41,4,5,22]
const EXTRA:=6*W*5
const FIRST:=555
const SHOULDER:=[Vector3(.136633,1.405594,.002043),Vector3(-.150019,1.413167,-.017104)]
const Cuff=preload("res://avatar/cuff.gd")
var x:=PackedVector3Array()
var old:=PackedVector3Array()
var guide:=PackedVector3Array()
var rest:=PackedVector3Array()
var previous:=0.
var collisions:=0
var load_ratio:=PackedFloat32Array([0.,0.])

const Profiles = preload("res://avatar/cloth/profile.gd")
var material: Dictionary
var stretch: float

func _init(profile: Profiles = null) -> void:
	var proxy: Dictionary = (profile if profile else Profiles.standard()).regions.sleeve_shoulders
	rest = proxy.rest
	material = proxy.material
	stretch = material.stretch_gain/material.mass_ratio
	x=rest.duplicate()
	old=x.duplicate()
	guide=x.duplicate()

func link(i:int,j:int,d:float,stiff:float):
	var v:=x[j]-x[i]
	var n:=v.length()
	if n<.00001: return
	var corr:=v*((n-d)/n*minf(1.,stiff*stretch)*(.26 if n<d else 1.))
	if i%COUNT<H: x[j]-=corr
	else:
		x[i]+=corr*.5
		x[j]-=corr*.5

func step(frames:Array[Transform3D],dt:float,reset:bool,move:Transform3D,down:Vector3):
	var steps:=clampi(ceili(dt*90.),1,9)
	var h:=clampf(dt/steps,.001,.012)
	var damping := exp(-float(material.damping_per_s)*h)
	var arm_radius: float = material.arm_radius_m
	collisions=0
	for side in 2:
		var root:=side*COUNT
		var upper:=frames[23 if side==0 else 4]
		var lower:=frames[24 if side==0 else 5]
		var a:Vector3=upper*SHOULDER[side]
		var b:Vector3=lower*Cuff.ELBOW[side]
		var end:Vector3=lower*Cuff.WRIST[side]
		var spread:=smoothstep(.18,.43,(end-a).slide(down).length())
		var over:=upper.basis.x*(1. if side==0 else -1.)
		spread*=smoothstep(.23,.92,-down.dot(over))
		load_ratio[side]=spread
		for c in W:
			var fit:=upper.interpolate_with(lower,smoothstep(2.6,5.2,c))
			for r in H:
				var i:=root+c*H+r
				guide[i]=fit*rest[i]
				if reset or c==0:
					x[i]=guide[i]
					old[i]=x[i]
				else:
					x[i]=move*x[i]
					old[i]=move*old[i]
		for sub in steps:
			for i in range(root+H,root+COUNT):
				var v:=(x[i]-old[i])*(h/maxf(.001,previous if sub==0 else h))
				old[i]=x[i]
				x[i]+=v.limit_length(.037)*damping+down*(9.81*h*h)
			for rep in 3:
				for c in range(1,W):
					for r in H:
						var i:=root+c*H+r
						link(i-H,i,.067,.81)
						if r:
							link(i-1,i,rest[i].distance_to(rest[i-1])*1.08,.87)
							link(i-H-1,i,.101,.34)
						if r+1<H: link(i-H+1,i,.101,.34)
						if c>=2: link(i-2*H,i,.128,.28)
						if r>=2: link(i-2,i,rest[i].distance_to(rest[i-2])*1.04,.27)
				for i in range(root+H,root+COUNT):
					var k:=absi(i%H-MID)
					# A closed facing bounds material travel, while allowing
					# the two sides to slip over a frictional arm.
					var slack:=(.020+spread*(.035+.024*k))*(.60 if i>=root+COUNT-H else 1.)
					x[i]=guide[i]+(x[i]-guide[i]).limit_length(slack)
					var q:=Geometry3D.get_closest_point_to_segment(x[i],a,b)
					var t:=Geometry3D.get_closest_point_to_segment(x[i],b,end)
					if t.distance_squared_to(x[i])<q.distance_squared_to(x[i]): q=t
					var n:=x[i]-q
					var radius:=arm_radius+.020*smoothstep(.10,.45,q.distance_to(end))
					if n.length_squared()<radius*radius:
						x[i]=q+n.normalized()*radius
						old[i]=old[i].lerp(x[i],.18)
						collisions+=1
		# The two sleeve faces and their inner returns share neighbours.
		# Transfer offsets to garment-only copies, retaining the source
		# bend weights when the cloth is compressed against the torso.
		for c in W:
			for level in 5:
				var i:=root+c*H+level*2
				var before:=maxi(i-H,root+level*2)
				var after:=mini(i+H,root+COUNT-H+level*2)
				var tangent:=(guide[after]-guide[before]).normalized()
				var new_tangent:=(x[after]-x[before]).normalized()
				var axis:=tangent.cross(new_tangent)
				var angle:=minf(axis.length(),.38)*spread
				var rotation:=Basis(axis.normalized(),angle) if angle>.0001 else Basis.IDENTITY
				var offset:=(x[i]-guide[i])*spread
				for channel in 3:
					var k:=side*3+channel
					var dest:=FIRST+(k*W+c)*5+level
					var source:=frames[SOURCES[k]]
					var center:=source*rest[i]
					source.basis=rotation*source.basis
					source.origin=center+offset-source.basis*rest[i]
					frames[dest]=source
	previous=h

func bind_section(p:Vector3,j:PackedInt32Array,w:PackedFloat32Array,k:int):
	var uv:=map(p)
	if uv.z<=0.: return
	var col:=mini(3,int(uv.x*.5))
	var row:=mini(W-2,int(uv.y))
	var f:=uv.x*.5-col
	var t:=uv.y-row
	var ids:=j.slice(k,k+8)
	var weights:=w.slice(k,k+8)
	for slot in 8:
		var channel:=SOURCES.find(ids[slot])
		if channel<0 or weights[slot]<=0.: continue
		var n:=FIRST+(channel*W+row)*5+col
		var weight:=weights[slot]*uv.z
		ids.append_array(PackedInt32Array([n,n+1,n+5,n+6]))
		weights.append_array(PackedFloat32Array([weight*(1.-f)*(1.-t),weight*f*(1.-t),weight*(1.-f)*t,weight*f*t]))
		weights[slot]*=1.-uv.z
	var total:=0.
	for slot in 8:
		var best:=0
		for l in range(1,weights.size()):
			if weights[l]>weights[best]: best=l
		j[k+slot]=ids[best]
		w[k+slot]=weights[best]
		total+=weights[best]
		weights[best]=-1.
	for slot in 8: w[k+slot]/=total

func map(p:Vector3)->Vector4:
	var side:=int(p.x<0.)
	var u:=clampf((1.409-p.y)/.46,0.,1.)
	var ax:=.15+.235*(1.413-p.y)+.165*maxf(1.19-p.y,0.)-(.01 if side==0 else 0.)
	var z:=lerpf(.002,.148,u*u) if side==0 else -.017-.018*sin(PI*u)
	var dy:=absf(p.x)-ax
	var face:=(p.z-z)/.070
	var dist:=clampf((.089-dy)/.054,0.,4.)
	var v:=4.+clampf(face,-1.,1.)*maxf(dist,smoothstep(.0,.055,absf(p.z-z)))
	var share:=smoothstep(.133,.166,absf(p.x))*smoothstep(1.014,1.114,p.y)*(1.-smoothstep(1.338,1.399,p.y))
	share*=smoothstep(-.091,-.009,dy)
	# Preserve the fitted seam where the inside return already lies
	# directly against the arm. Only the excess can slide or fold.
	share*=smoothstep(.069,.098,Vector2(dy,p.z-z).length())
	return Vector4(v,u*8.,share,FIRST+side*COUNT)
