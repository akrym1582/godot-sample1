extends RefCounted
# Closed draw-free sleeve edges in anatomical order L/R. Coordinates
# from the Lite bind pose and radial sections of the kosode at the wrist.
const N:=12
const START:=499
const BANDS:=8
const CREST:=START+2*N
const LIP:=[55,52]
const STITCH:=[Vector3(.299,.845,.122),Vector3(-.3425681,.8400772,-.0650806)]
const WRIST:=[Vector3(.284681,.96218,.147732),Vector3(-.299848,.94814,-.004055)]
const ELBOW:=[Vector3(.193199,1.188759,.047627),Vector3(-.202554,1.191456,-.036595)]
const RADII:=[[86,70,55,51,48,46,55,69,86,89,81,78],[43,46,51,53,66,83,84,75,82,93,69,49]]
var base:=PackedVector3Array()
var points:=PackedVector3Array()
var last:=PackedVector3Array()
var hit:=PackedByteArray()
var step_time:=0.

const Profiles = preload("res://avatar/cloth/profile.gd")
var material: Dictionary
var stretch: float

func _init(profile: Profiles = null) -> void:
	var proxy: Dictionary = (profile if profile else Profiles.standard()).regions.sleeve_cuffs
	base = proxy.rest
	material = proxy.material
	stretch = material.stretch_gain/material.mass_ratio
	points=base.duplicate()
	last=base.duplicate()
	hit.resize(2*N)

func bind_vertex(p:Vector3,ids:PackedInt32Array,weights:PackedFloat32Array,k:int):
	var s:=int(p.x<0.)
	var d:Vector3=p-WRIST[s]
	var y:Vector3=(ELBOW[s]-WRIST[s]).normalized()
	var x:=y.cross(Vector3.BACK).normalized()
	var length:=d.dot(y)
	var r:=d.slide(y).length()
	var share:=(1.-smoothstep(.031,.099,absf(length)))*(1.-smoothstep(.078,.116,r))
	# Split fitted facing transforms into bands without displacing
	# neighbouring fabric or dropping existing skin influences.
	var outer:=smoothstep(.022,.071,d.dot(x)*(1. if s==0 else -1.))
	var gain:=outer*smoothstep(-.050,.012,length)*(1.-smoothstep(.072,.199,length))*(1.-smoothstep(.102,.140,r))
	var band:=roundi(gain*BANDS)
	if band>0:
		for j in range(k,k+8):
			for part in 2:
				if ids[j]==PANELS[s][part]:
					ids[j]=CREST+(s*2+part)*BANDS+band-1
					break
	if share<=0.: return
	var u:=fposmod(atan2(d.dot(x.cross(y)),d.dot(x))*N/TAU-.5,N)
	var c:=int(u)%N
	var sum:=0.
	for j in 8: weights[k+j]*=1.-share
	for j in 2:
		var low:=k
		for l in range(k+1,k+8):
			if weights[l]<weights[low]: low=l
		var w:=(u-floorf(u) if j else 1.-u+floorf(u))*share
		if w>weights[low]:
			ids[low]=START+s*N+(c+j)%N
			weights[low]=w
	for j in 8: sum+=weights[k+j]
	for j in 8: weights[k+j]/=sum

func edge(a:int,b:int,strength:float):
	var d:=points[b]-points[a]
	var corr:=d*(.5*minf(1.,strength*stretch)*(1.-base[a].distance_to(base[b])/maxf(.00001,d.length())))
	points[a]+=corr
	points[b]-=corr

# Transport the cuff's section along the sleeve. A round forearm turning
# inside the opening supplies no torque in the absence of friction.
# Garment-only copies, in the fixed export bind order. The original
# arm, hand and fingers are still animated by the main skeleton.
const PANELS := [[24,41,55,56,58,70,68,60,69,67],[5,22,52,53,59,79,77,61,78,76]]
const AUDIT := [24,41,56,58,70,68,60,69,67,5,53,59,79,77,61,78,76,55,4,22,23,52]
var sleeve: Array[Transform3D]=[]
var mitten: Array[Transform3D]=[]

func transport(frames:Array[Transform3D]):
	sleeve.clear()
	mitten.clear()
	for s in 2:
		var upper:=frames[23 if s==0 else 4]
		var fore:=frames[24 if s==0 else 5]
		var hand:=frames[25 if s==0 else 6]
		var axis:Vector3=(WRIST[s]-ELBOW[s]).normalized()
		var wrist:Vector3=fore*WRIST[s]
		# Preserve the authored elbow hinge. Parallel transport only
		# the residual swing, so pronation stays inside the sleeve.
		var target:=fore.basis*axis
		var local:=upper.basis.transposed()*target
		var hinge:=atan2(axis.y*local.z-axis.z*local.y,axis.y*local.y+axis.z*local.z)
		var bent:=upper.basis*Basis(Vector3.RIGHT,hinge)
		var rest:=Basis(Quaternion((bent*axis).normalized(),target.normalized()))*bent
		sleeve.append(Transform3D(rest,wrist-rest*WRIST[s]))
		# Only the finger direction is needed for the round contact
		# volumes. Never use the palm normal as a fabric direction.
		var undo:Transform3D=sleeve[s]*fore.affine_inverse()
		for k in PANELS[s]:
			frames[k]=undo*frames[k]
		var bend:=Basis(Quaternion(-rest.y.normalized(),-hand.basis.y.normalized()))*rest
		mitten.append(Transform3D(bend,wrist-bend*WRIST[s]))

func solve(frames:Array[Transform3D],dt:float,reset:bool,move:Transform3D,down:Vector3):
	var count:=clampi(ceili(dt*120.),1,12)
	var h:=clampf(dt/count,.001,.01)
	var damping := exp(-float(material.damping_per_s)*h)
	var arm_radius: float = material.arm_radius_m
	hit.fill(0)
	for s in 2:
		var fore:=sleeve[s]
		var hand:=mitten[s]
		var wrist:Vector3=fore*WRIST[s]
		var elbow:Vector3=fore*ELBOW[s]
		var palm:Vector3=wrist-hand.basis.y*.079
		var axis:=(elbow-wrist).normalized()
		var start:=N*s
		var reach:=smoothstep(.65,.98,axis.slide(down).length())
		var outward:Vector3=fore.basis*(WRIST[s]-ELBOW[s]).cross(Vector3.BACK).normalized()*(1. if s==1 else -1.)
		var load:=smoothstep(.50,.99,-outward.dot(down))
		for i in range(start,start+N):
			if reset:
				points[i]=fore*base[i]
				last[i]=points[i]
			else:
				points[i]=move*points[i]
				last[i]=move*last[i]
		for step in count:
			for i in range(start,start+N):
				var v:=(points[i]-last[i])*(h/maxf(.001,step_time if step==0 else h))*damping
				last[i]=points[i]
				points[i]+=v.limit_length(h*2.2)+down*9.81*h*h
			for iteration in 3:
				for c in N:
					edge(start+c,start+(c+1)%N,.86)
					edge(start+c,start+(c+2)%N,.28-.225*load)
				for i in range(start,start+N):
					# Tailoring tension limits slip along the sleeve and keeps
					# each arc on the correct side, without pinning its position.
					var anchor:Vector3=fore*base[i]
					var d:=points[i]-anchor
					var axial:=d.dot(axis)
					var slack:=d.slide(axis)
					points[i]=anchor+axis*clampf(axial,-.010,.023)+slack.limit_length(.021+.030*reach+.005*load)
					points[i]-=(slack*(310.-210.*reach-55.*load)+axis*axial*420.)*h*h/3.
					for end in [palm,elbow]:
						var q:=Geometry3D.get_closest_point_to_segment(points[i],wrist,end)
						var sep:=points[i]-q
						var size:=arm_radius+.009*smoothstep(.0,.052,q.distance_to(wrist))
						if sep.length()<size:
							hit[i]=1
							points[i]=q+sep.normalized()*size
							last[i]=last[i].lerp(points[i],.16)
		for i in range(start,start+N):
			frames[START+i]=Transform3D(fore.basis,points[i]-fore.basis*base[i])
		# Two adjacent cloth samples bear on the forearm. Propagate
		# their measured inward travel, never palm rotation.
		var c0:=start+(0 if s==0 else N/2)
		var c1:=start+(N-1 if s==0 else N/2-1)
		var travel:=((fore*base[c0]-points[c0])+(fore*base[c1]-points[c1]))*.5
		var press:=load*clampf(travel.dot(outward),0.,.042)
		for part in 2:
			var source:=frames[PANELS[s][part]]
			for b in BANDS:
				var target:=CREST+(s*2+part)*BANDS+b
				frames[target]=source
				frames[target].origin-=outward*press*(b+1)/BANDS
	step_time=h

# Right opening sits beside the thumb. Protect the raised thumb pad
# and the opposite inner facing when the fingers flex into the pocket.
func facing(frames:Array[Transform3D]):
	var hand:=mitten[1]
	var thumb:=hand*Vector3(-.289,.916,.035)
	for c in [1,2,3]:
		var i:int=N+c
		var normal:=hand.basis.z
		var projected:=(points[i]-thumb).dot(normal)
		var delta:=normal*clampf(.016-projected,0.,.014)
		# Local facing allowance does not feed back into Verlet velocity.
		frames[START+i].origin+=delta
	for c in [10,11,0,1]:
		var i:int=N+c
		var delta:=points[i]-(hand*WRIST[1])
		var side:=hand.basis.x
		var radius:=.043 if c==0 or c==11 else .026
		var press:=clampf(radius-delta.dot(side),0.,.026)*(1.-smoothstep(.048,.079,absf(delta.dot(hand.basis.z))))
		frames[START+i].origin+=side*press
	var tip:=hand*Vector3(-.298,.831,-.022)
	var lip:=frames[52]*Vector3(-.303,.842,-.050)
	var normal:=-hand.basis.z
	var flex:=maxf(0.,(sleeve[1].basis.y-hand.basis.y).dot(normal))
	var depth:=clampf(.045-(lip-tip).dot(normal),0.,.080)
	frames[52].origin+=normal*depth*smoothstep(.0,.12,flex)
	# Palm side spans two arcs beside the middle fingers. Correct the
	# actual material offset, not the distance to the forearm axis.
	var edge:=Vector3(-.344,.920,-.063)
	var pad:=hand*Vector3(-.300,.881,-.031)
	var v:Vector3=((frames[START+N+7]*edge).lerp(frames[START+N+8]*edge,.55))-pad
	var push:=normal*clampf(.016-v.dot(normal),0.,.026)*(1.-smoothstep(.027,.053,v.slide(normal).length()))
	for c in [7,8]:
		frames[START+N+c].origin+=push
	var corner:=Vector3(-.294,.856,-.028)
	var sample:Vector3=(frames[52]*corner)*.64+(frames[22]*corner)*.14+(frames[START+N+10]*corner)*.22
	var gap:=sample-hand*Vector3(-.299,.855,-.026)
	var allowance:=clampf(.019-gap.dot(normal),0.,.021)*(1.-smoothstep(.018,.046,gap.slide(normal).length()))
	frames[52].origin+=normal*allowance
	for c in [10,11]:
		frames[START+N+c].origin+=normal*allowance

func left_facing(frames:Array[Transform3D]):
	# The left hand sits forward of the facing. Keep the inner lip
	# outside the fingers without changing the body's bind transform.
	var hand:=mitten[0]
	var q: Vector3 = STITCH[0]
	var sample:Vector3=(frames[55]*q)*.32+(frames[24]*q)*.22+(frames[41]*q)*.19+(frames[START+7]*q)*.08+(frames[90]*q)*.11+(frames[START+8]*q)*.08
	var gap:=sample-hand*Vector3(.294,.874,.153)
	var n:=-hand.basis.z
	# Allow for the outer edge of the little finger during the arm swing.
	var shift:=clampf(.039-gap.dot(n),0.,.030)*(1.-smoothstep(.022,.060,gap.slide(n).length()))
	frames[55].origin+=n*shift/.32
	var fore:=sleeve[0]
	var axis:Vector3=fore*Vector3(.260,1.02,.13)
	for j in [3,4,5]:
		var p:=Vector3(.246,.997,.182)
		var inner:Vector3=frames[START+j]*p-axis
		var dir:Vector3=-fore.basis.x
		var fix:=clampf(.040-inner.dot(dir),0.,.022)*(1.-smoothstep(.032,.077,inner.slide(dir).length()))
		frames[START+j].origin+=dir*fix

# Free end of the opening. A short, inextensible line hanging from the
# support, integrated in the same moving frame as the wrist ring.
var line_dt:=0.
var ends:=[Vector3.ZERO,Vector3.ZERO]
var past:=[Vector3.ZERO,Vector3.ZERO]
func hanging_edge(frames:Array[Transform3D],dt:float,reset:bool,move:Transform3D,down:Vector3,drive_pocket:=true):
	var steps:=clampi(ceili(dt*120.),1,12)
	var h:=clampf(dt/steps,.001,.010)
	for s in 2:
		var fore:=sleeve[s]
		var wrist:Vector3=fore*WRIST[s]
		var axis:Vector3=(fore*ELBOW[s]-wrist).normalized()
		var outward:Vector3=fore.basis*(ELBOW[s]-WRIST[s]).cross(Vector3.BACK).normalized()*(1. if s==0 else -1.)
		var upright:=smoothstep(.53,.98,-outward.dot(down))
		var p:Vector3=move*ends[s]
		var q:Vector3=move*past[s]
		if reset:
			p=wrist-axis*.105
			q=p
		for k in steps:
			var ratio:=h/line_dt if k==0 and line_dt>0. else 1.
			var v:=((p-q)*ratio).limit_length(h*2.6)*exp(-13.*h)
			q=p
			p+=v+down*9.81*h*h
			var radial:=p-wrist
			p=wrist+(radial.normalized() if radial.length_squared()>1e-10 else down)*.105
		ends[s]=p
		past[s]=q
		# The facing can pull down on the pocket but goes slack
		# on descent. Do not let the moving wrist drive it through the palm.
		var sag:=p-wrist+axis*.105
		var delta:=sag*upright*smoothstep(0.,.025,sag.dot(down))
		var hem: int = LIP[s]
		frames[hem].origin+=delta*1.05
		for c in N:
			var i:=s*N+c
			var depth:float=(fore*base[i]-wrist).dot(down)
			frames[START+i].origin+=delta*smoothstep(-.057,.032,depth)*.68
		# Transfer tension across the existing 6 x 8 pocket. The
		# lower rows retain their simulated height and lateral folds.
		if not drive_pocket: continue
		for i in 48:
			var u:=float(i%6)/5.
			var w:=.24+.76*smoothstep(.0,.82,u)
			var v:=float(i/6)/7.
			frames[80+s*48+i].origin+=delta.slide(down)*w*(.93+.21*v)+down*delta.dot(down)*w*.64*(1.-.77*v)
	line_dt=h
