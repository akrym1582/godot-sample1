extends Skeleton3D
# Body skinned only on the fitted side of the sewing line. Each hanging
# pocket is a separate single-layer grid, shared by the two rendered faces.
const W := 6
const H := 8
const COUNT := W*H
const FIT := 80
var mesh := MeshInstance3D.new()
var skins: Array[ArrayMesh] = []
var support := PackedFloat32Array()
var rest := PackedVector3Array()
var pos := PackedVector3Array()
var last := PackedVector3Array()
var links := PackedVector4Array()
var frames: Array[Transform3D] = []
var prev := Transform3D.IDENTITY
var old_h := 0.
var contact := true
var bind_ids := PackedInt32Array()

const Wrap = preload("res://avatar/wrap.gd")
var garment: Wrap

# Underarm gusset. Paired translation channels inherit only the seam
# transforms. Distribution across the cloth is in bind space, not a
# rotation of the hand. The wrist rim and the arm-facing top stay fitted.
const GUSSET := 337
const SUPPORT := [23,24,41,4,5,22]
var fall := PackedVector3Array()
var velocity := PackedVector3Array()
var prior := PackedVector3Array()
var seam_speed := PackedVector3Array()

func underarm(p:Vector3) -> float:
	var x:=absf(p.x)
	var ax:=.15+.235*(1.413-p.y)+.165*maxf(1.19-p.y,0.)
	if p.x>0.: ax-=.010
	var across:=1.-smoothstep(-.030,.037,x-ax)
	# Inner lip of the opening: do not pull the palm-side seam
	# through the wrist as the arm descends.
	var rim:=smoothstep(.219,.26,x)*(1.-smoothstep(.994,1.08,p.y))
	return (1.-rim)*across*smoothstep(.123,.163,x)*smoothstep(.752,.955,p.y)*(1.-smoothstep(1.33,1.408,p.y))

func hang(dt:float,down:Vector3,reset:bool) -> void:
	# The unsupported depth grows from armhole to elbow. Resolve
	# gravity normal to the resting grain, damp the returning fold.
	for k in SUPPORT.size():
		var anchor:=frames[SUPPORT[k]]
		var side:=1. if k<3 else -1.
		var axis:=anchor.basis*Vector3(.30*side,-.954,0.)
		var reach:=smoothstep(.334,.94,absf(axis.x))
		var depth:float=[.262,.278,.266][k%3]
		var target:=down*reach*depth
		# A separate mass below each section of the sleeve, driven
		# by acceleration of its support. Only feed this into the
		# hanging region, never the fitted rim.
		var ref_point := Vector3(side*(.183+.047*(k%3)),1.285-.126*(k%3),0.)
		var point:=anchor*ref_point
		var speed:=((point-prior[k])/maxf(.004,dt)).limit_length(3.)
		if reset:
			speed=Vector3.ZERO
			seam_speed[k]=speed
			fall[k]=target
			velocity[k]=Vector3.ZERO
		var impulse:=(seam_speed[k]-speed).limit_length(.75)
		velocity[k]+=impulse*reach*.72
		seam_speed[k]=speed
		prior[k]=point
		var count:=clampi(ceili(dt*120.),1,12)
		var h:=clampf(dt/count,0.,1./120.)
		for sub in count:
			velocity[k]=(velocity[k]+(target-fall[k])*405.*h)*exp(-24.*h)
			fall[k]+=velocity[k]*h
		# Gather slack toward the pocket rather than leave a notch
		# between the bell under the elbow and the hanging end.
		anchor.origin+=fall[k]+Vector3.RIGHT*side*fall[k].length()*(.26 if k%3 else .085)
		frames[GUSSET+k]=anchor

func init(full := false) -> void:
	if full:
		garment=Wrap.new()
		fall.resize(SUPPORT.size())
		velocity.resize(SUPPORT.size())
		prior.resize(SUPPORT.size())
		seam_speed.resize(SUPPORT.size())
	var size := FIT+COUNT*2+(Wrap.COUNT+SUPPORT.size() if full else 0)
	for i in size:
		add_bone("Cloth%d"%i)
	frames.resize(size)
	for side in 2:
		for r in H:
			for c in W:
				var u := float(c)/(W-1)
				var v := float(r)/(H-1)
				var y := lerpf(seam(u),.546,v)
				var rail := span(y,side)
				var x := lerpf(.286+.046*u,.359,v) if side==0 else -lerpf(.222+.098*u,.353,v)
				var i := rest.size()
				var edit:Vector4=(Wrap.P.LEFT if side==0 else Wrap.P.RIGHT).get(i%COUNT,Vector4.ZERO)
				support.append(edit.w)
				rest.append(Vector3(x,y,rail.x+u*rail.y)+Vector3(edit.x,edit.y,edit.z))
				if r==0: continue
				link(i,i-W,.91)
				if c>0:
					link(i,i-1,.73)
					link(i,i-W-1,.41)
					link(i-1,i-W,.41)
				if c>1: link(i,i-2,.32)
				if r>1: link(i,i-2*W,.42)
	add_child(mesh)
	mesh.skeleton=NodePath("..")
	mesh.skin=create_skin_from_rest_transforms()
	mesh.extra_cull_margin=1.

func link(i:int,j:int,k:float) -> void:
	links.append(Vector4(i,j,rest[i].distance_to(rest[j]),k))

# Elliptic wrist openings have different taper and offset in bind space.
func seam(u:float) -> float:
	return 1.022-.156*u

func span(y:float,side:int) -> Vector2:
	var taper := smoothstep(.0,.27,.81-y)
	return Vector2(-.068+.12*taper,.235-.171*taper) if side==0 else Vector2(-.225+.073*taper,.232-.174*taper)

func coordinate(p:Vector3) -> Vector4:
	var side := int(p.x<0.)
	var rail := span(p.y,side)
	var u := clampf((p.z-rail.x)/rail.y,0.,1.)
	var depth := seam(u)-p.y
	var v := clampf(depth/(seam(u)-.546),0.,1.)
	var opening := .029*smoothstep(.57,.9,u) if side==1 else .017*u
	var free := smoothstep(.01+opening,.136+opening*.71,depth)*smoothstep(.135,.187,absf(p.x))
	return Vector4(u*(W-1),v*(H-1),free,side*COUNT)

func split(part: MeshInstance3D) -> ArrayMesh:
	var a := part.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[0]
	var j: PackedInt32Array = a[10].duplicate()
	var w: PackedFloat32Array = a[11].duplicate()
	var tri: PackedInt32Array = a[12]
	var flags := PackedByteArray()
	flags.resize(p.size())
	if garment:
		for band in (Wrap.P.NEAR if p.size()==58832 else Wrap.P.FAR):
			for i in range(band[0],band[1]): flags[i]=band[2]
	else:
		var use := PackedByteArray()
		for k in part.skin.get_bind_count():
			var key := String(part.skin.get_bind_name(k))
			use.append(int(key.begins_with("Leaf") or key.begins_with("Tuck")))
		for i in p.size():
			if p[i].y>.86: continue
			for k in range(8*i,8*i+8):
				if use[j[k]] and w[k]>.0: flags[i]=1
		var changes := true
		while changes:
			changes = false
			for i in range(0,tri.size(),3):
				var v := flags[tri[i]]+flags[tri[i+1]]+flags[tri[i+2]]
				if v!=0 and v!=3:
					for k in 3: flags[tri[i+k]]=1
					changes = true
	var remap := PackedInt32Array()
	remap.resize(p.size())
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	var idx := PackedInt32Array()
	var keep := PackedInt32Array()
	var cols := PackedColorArray()
	var verts := PackedVector3Array()
	var norm := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var color: PackedColorArray = a[3]
	var normal: PackedVector3Array = a[1]
	for i in p.size():
		if flags[i]==0: continue
		remap[i] = verts.size()
		verts.append(p[i])
		# Use a fitted ivory underlayer behind the hakama side vents.
		# The original hips stay available for offline contact checks.
		cols.append(Color(.745,.716,.659) if flags[i]==Wrap.P.LINING else color[i])
		norm.append(normal[i])
		var uv := coordinate(p[i]) if flags[i]==1 else Vector4.ZERO
		if garment and flags[i]==1:
			var loose:=underarm(p[i])
			if loose>0.:
				# Six duplicates are shared by both LODs. Preserve the
				# original bind transforms when gravity has no lever arm.
				var ids:=j.slice(8*i,8*i+8)
				var ws:=w.slice(8*i,8*i+8)
				for slot in 8:
					var g:=SUPPORT.find(ids[slot])
					if g<0 or ws[slot]<=0.: continue
					ids.append(GUSSET+g)
					ws.append(ws[slot]*loose)
					ws[slot]*=1.-loose
				var sum_w:=0.
				for slot in 8:
					var best:=0
					for h in range(1,ws.size()):
						if ws[h]>ws[best]: best=h
					j[i*8+slot]=ids[best]
					w[i*8+slot]=ws[best]
					sum_w+=ws[best]
					ws[best]=-1.
				for slot in 8: w[i*8+slot]/=sum_w
		var panel := garment!=null and uv.z<=0.
		if panel: uv=garment.coordinate(p[i],flags[i])
		var k := 8*i
		if uv.z<=0.:
			bones.append_array(j.slice(k,k+8))
			weights.append_array(w.slice(k,k+8))
			continue
		var cord := panel and uv.w>=Wrap.N
		var width := (Wrap.P.T if cord else Wrap.W) if panel else W
		var stride := 0 if cord else width
		var col := mini(int(uv.x),width-2)
		var row := mini(int(uv.y),(Wrap.P.H if panel else H)-2)
		var n := (Wrap.FIRST if panel else FIT)+int(uv.w)+row*width+col
		var x := uv.x-col
		var y := uv.y-row
		# Blend all eight existing seam influences, including the local
		# crease controls, then retain the eight largest contributions.
		var source := j.slice(k,k+8)
		source.append_array(PackedInt32Array([n,n+1,n+stride,n+stride+1]))
		var mix := w.slice(k,k+8)
		for t in 8: mix[t]*=1.-uv.z
		mix.append_array(PackedFloat32Array([(1.-x)*(1.-y)*uv.z,x*(1.-y)*uv.z,(1.-x)*y*uv.z,x*y*uv.z]))
		var total := 0.
		for t in 8:
			var best := 0
			for z in range(1,12):
				if mix[z]>mix[best]: best=z
			total+=mix[best]
			bones.append(source[best])
			weights.append(mix[best])
			mix[best]=-1.
		for t in range(weights.size()-8,weights.size()): weights[t]/=total
	for t in tri:
		if flags[t]: idx.append(remap[t])
		else: keep.append(t)
	print("WAFUKU " if garment else "KOSODE ",verts.size()," ",idx.size()/3)
	b[0]=verts
	b[1]=norm
	b[3]=cols
	b[10]=bones
	b[11]=weights
	b[12]=idx
	a[12]=keep
	var model := ArrayMesh.new()
	var silk := ArrayMesh.new()
	var mat := part.mesh.surface_get_material(0)
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	model.surface_set_material(0,mat)
	silk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,b,[],{},Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	silk.surface_set_material(0,mat)
	skins.append(silk)
	return model

var pins := PackedVector3Array()
var wake := Vector2.ZERO
var previous_pins := PackedVector3Array()

func step(m,tube,skin: Skin,dt:float) -> void:
	# The GLB bind table and Skeleton3D use different index orders.
	if bind_ids.is_empty():
		for k in FIT: bind_ids.append(m.rig.find_bone(skin.get_bind_name(k)))
	for k in FIT:
		frames[k]=m.rig.get_bone_global_pose(bind_ids[k])*skin.get_bind_pose(k)
	var world: Transform3D = m.rig.global_transform
	var belt := frames[0]
	var move := world.affine_inverse()*prev
	prev=world
	var reset := pos.is_empty() or dt<=0. or dt>.09 or move.origin.length()>.44
	if reset:
		pos.resize(rest.size())
		last.resize(rest.size())
		pins.resize(2*W)
		old_h=0.
	previous_pins=pins.duplicate()
	var hands: Array[Transform3D]=[]
	for side in 2:
		var tag := "L" if side==0 else "R"
		var fore: Transform3D = m.rig.get_bone_global_pose(m.ids["Elbow"+tag])*Transform3D(Basis.IDENTITY,-m.rest["Elbow"+tag])
		var drape: Transform3D = m.rig.get_bone_global_pose(m.ids["Drape"+tag])*Transform3D(Basis.IDENTITY,-m.rest["Drape"+tag])
		hands.append(m.rig.get_bone_global_pose(m.ids["Hand"+tag]))

		for c in W:
			var q := rest[side*COUNT+c]
			var u := float(c)/(W-1)
			pins[side*W+c]=(fore*q).lerp(drape*q,.91-.39*u)
	solve(tube,dt,belt,move,reset,hands)

# The pins carry the sewn edge. No arm transform is applied to free rows.
# For the fixed-seam test, the colliders can be swept independently.
func solve(tube,dt:float,belt:Transform3D,move:Transform3D,reset:bool,hands:Array[Transform3D]) -> void:
	var inv := belt.affine_inverse()
	for i in rest.size():
		var k := (i/COUNT)*W+i%W
		if reset:
			pos[i]=pins[k]+belt.basis*(rest[i]-rest[(i/COUNT)*COUNT+i%W])
			last[i]=pos[i]
		else:
			var delta := ((move*pos[i]-pos[i])*.12).limit_length(.045)
			pos[i]+=delta
			last[i]+=delta
	if reset:
		previous_pins=pins.duplicate()
		wake=Vector2.ZERO
	if garment:
		# Directional loading from the actual sewn edge, in waist space.
		for side in 2:
			var travel := Vector3.ZERO
			for k in range(side*W,side*W+W): travel+=pins[k]-previous_pins[k]
			var flow := clampf(travel.dot(belt.basis.z)/(W*maxf(.004,dt)*1.45),-1.,1.)
			wake[side]=lerpf(wake[side],flow,1.-exp(-dt*15.))
	var sub := clampi(ceili(90.*dt),1,9)
	var h := clampf(dt/sub,.001,.012)
	for iteration in sub:
		for i in rest.size():
			var k := (i/COUNT)*W+i%W
			var top := (i/COUNT)*COUNT+i%W
			if i%COUNT<W:
				pos[i]=previous_pins[k].lerp(pins[k],float(iteration+1)/sub)
				continue
			var v := (pos[i]-last[i])*(h/maxf(h*.25,old_h))
			last[i]=pos[i]
			var base := COUNT*(i/COUNT)
			var center := (pos[base]+pos[base+W-1])*.5
			var mid := (rest[base]+rest[base+W-1])*.5
			var shape := center+belt.basis*(rest[i]-mid)
			var f := float((i%COUNT)/W)/(H-1)
			var delta_p := pos[top]-center-belt.basis*(rest[top]-mid)
			shape+=delta_p*(1.-f)
			var drift := inv.basis*(center-belt*mid)
			var carry := .24 if i<COUNT else .66
			shape+=belt.basis.z*clampf(drift.z*carry,-.012,.175)*f
			var force := Vector3.DOWN*9.81+(shape-pos[i])*(245.+support[i]*1250.)
			var pin_v := (pins[k]-previous_pins[k])/maxf(.004,dt)
			force.z+=clampf(pin_v.z,-2.2,2.2)*10.
			pos[i]+=v.limit_length(6.*h)*exp(-17.*h)+force*h*h
		for iteration2 in 3:
			for e in links:
				var i := int(e.x)
				var j := int(e.y)
				var d := pos[j]-pos[i]
				d *= (1.-e.z/maxf(.00001,d.length()))*e.w
				if j%COUNT<W: pos[i]+=d
				else:
					pos[i]+=d*.5
					pos[j]-=d*.5
			for i in rest.size():
				if i%COUNT<W: continue
				var side := i/COUNT
				var s := 1. if side==0 else -1.
				var top := side*COUNT+i%W
				var row := float((i%COUNT)/W)/(H-1)
				var line := pos[top].lerp(pos[top+COUNT-W],row)
				if garment:
					# Allow a bowed cross section between the two edges;
					# the centre trails at reversal. Zero at rim and hem.
					var across := float(i%W)/(W-1)
					var arch := 4.*across*(1.-across)
					var lag := wake[side]
					line+=belt.basis*Vector3(s*arch*(.004+.010*absf(lag)),0.,-(.002+.007*arch)*lag)*(4.*row*(1.-row))
				var bend := (line-pos[i])*.32
				pos[i]+=bend
				last[i]+=bend*.85
				# Maintain pocket width without welding the two free edges.
				var first := i-i%W
				var u := float(i%W)/(W-1)
				var chord := span(rest[i].y,side).y
				var mid := (pos[first]+pos[first+W-1])*.5
				var stretch := (pos[i]-mid).dot(belt.basis.z)
				var unfold := belt.basis.z*((u-.5)*chord-stretch)*.48
				pos[i]+=unfold
				last[i]+=unfold*.90
				var p := inv*pos[i]
				var d := p-Geometry3D.get_closest_point_to_segment(p,Vector3(.243,.90,-.014),Vector3(.517,.46,-.407))
				if side==0 and d.length()<.099: p.x+=.099-d.length()
				# Conservative trunk, live skirt side rail and scabbard limits.
				var width := .282*(1.-smoothstep(.13,.38,absf(p.z)))*smoothstep(.48,.71,p.y)*(1.-smoothstep(.95,1.21,p.y))
				if p.y>.6 and p.y<1.05 and absf(p.z)<.4:
					var row_id := clampi(roundi((1.006-p.y)/.0375),0,tube.H-1)
					var outer: Vector3 = tube.pos[row_id*tube.W+(tube.W/4 if side==0 else 3*tube.W/4)]
					var clearance := 1.-smoothstep(.104,.273,absf(outer.z-p.z))
					width=maxf(width,(s*outer.x+.124)*clearance*smoothstep(.60,.7,p.y))
				if side==1: width+=.036*smoothstep(.68,.81,p.y)*(1.-smoothstep(.04,.28,absf(p.z)))
				p.x=s*maxf(p.x*s,width)
				var correction := belt*p-pos[i]
				pos[i]+=correction
				last[i]+=correction*.8
				# Unilateral palm-side plane with a finite finger capsule.
				if contact:
					var hand := hands[side]
					var end := hand.origin-hand.basis.y*.168
					var distance := pos[i].distance_to(Geometry3D.get_closest_point_to_segment(pos[i],hand.origin,end))
					if distance<.238:
						var n := -hand.basis.z
						var push := maxf(0.,(.081 if side==0 else (.111 if garment else .108))-(pos[i]-hand.origin).dot(n))*(1.-smoothstep(.108,.211,distance))
						pos[i]+=n*push
						last[i]+=n*push*.89
		old_h=h
	for i in rest.size():
		frames[FIT+i]=Transform3D(belt.basis,pos[i]-belt.basis*rest[i])
	if garment:
		garment.step(tube,dt,move,reset,frames,wake)
		hang(dt,prev.basis.inverse()*Vector3.DOWN,reset)
	for k in frames.size():
		set_bone_pose_position(k,frames[k].origin)
		set_bone_pose_rotation(k,frames[k].basis.get_rotation_quaternion())
