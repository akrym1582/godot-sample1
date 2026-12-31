extends Skeleton3D
const Aoi = preload("res://avatar/aoi.gd")
const W := 24
const H := 9
const N := W*H
var rest := PackedVector3Array()
var pos := PackedVector3Array()
var last := PackedVector3Array()
var normals := PackedVector3Array()
var edges := PackedVector4Array()
var faces := PackedVector4Array()
var prev := Transform3D.IDENTITY
const Profiles = preload("res://avatar/cloth/profile.gd")
var material: Dictionary
var support := PackedFloat32Array()
var return_load := 0.
var prev_step := 0.
var mesh := MeshInstance3D.new()
var skins: Array[ArrayMesh] = []
var leg_contact := true
var cloth_frames := []
var other := []

func around(i: int, dx: int) -> int:
	return i-i%W+posmod(i+dx,W)

func link(i: int,j: int,k: float) -> void:
	edges.append(Vector4(i,j,rest[i].distance_to(rest[j]),k))

# Metres in the exporter's rest frame. One ring across both legs.
# The only prescribed nodes are [0,W). The last column wraps to zero.
func init(profile: Profiles = null) -> void:
	var region: Dictionary = (profile if profile else Profiles.standard()).regions.hakama_ring
	rest = region.rest
	support = region.support
	material = region.material
	for i in N:
		var a := TAU*(i%W)/W
		normals.append(Vector3(sin(a)*.71,0.,cos(a)).normalized())
		add_bone("Ring%d"%i)
	for edge: Vector3 in region.links:
		link(int(edge.x),int(edge.y),edge.z)
	faces.resize(N)
	other.resize(N)
	cloth_frames.resize(N)
	add_child(mesh)
	mesh.skeleton = NodePath("..")
	mesh.skin = create_skin_from_rest_transforms()
	mesh.extra_cull_margin = 1.

# Preserve pleat thickness by interpolating offsets, never flatten the
# rest vertices onto the proxy. See scripts/cloth_contacts.py for the audit.
func map_point(p: Vector3) -> Vector4:
	var y := clampf((1.006-p.y)/.30,0.,1.)
	var a := atan2((p.x+.013)/(.169+.048*y),(p.z+.004-.014*y)/(.122+.028*y))
	var u := fposmod(a/TAU*W,W)
	var v := y*(H-1)
	var row := mini(int(v),H-2)
	return Vector4(row*W+int(u)%W,u-floorf(u),v-row,0.)

func split(part: MeshInstance3D) -> ArrayMesh:
	var a := part.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[0]
	var j: PackedInt32Array = a[10]
	var w: PackedFloat32Array = a[11]
	var tri: PackedInt32Array = a[12]
	var flags := PackedByteArray()
	flags.resize(p.size())
	var use := PackedByteArray()
	for k in part.skin.get_bind_count():
		var name_key := String(part.skin.get_bind_name(k))
		use.append(int(name_key.begins_with("Hem") or name_key.begins_with("Fan")))
	for i in p.size():
		if p[i].y>1.04 or p[i].y<.69: continue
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
		cols.append(color[i])
		norm.append(normal[i])
		var uv := map_point(p[i])
		var n := int(uv.x)
		var m := around(n,1)
		bones.append_array(PackedInt32Array([n,m,n+W,m+W]))
		weights.append_array(PackedFloat32Array([(1.-uv.y)*(1.-uv.z),uv.y*(1.-uv.z),(1.-uv.y)*uv.z,uv.y*uv.z]))
	for t in tri:
		if flags[t]: idx.append(remap[t])
		else: keep.append(t)
	print("TUBE ",verts.size()," ",idx.size()/3," / ",p.size()," ",tri.size()/3)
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
	silk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,b)
	silk.surface_set_material(0,mat)
	skins.append(silk)
	return model

# Approximate the two skinned thighs with row-local tangent planes.
# When the knee rises the front normal tilts upward. A receding plane
# cannot attract the fabric. These are collision margins, not leg weights.
func body(m, belt: Transform3D) -> void:
	var base: Vector3 = m.rest.Pelvis
	var thigh_radius: float = material.thigh_radius_m
	var inner_radius: float = material.inner_thigh_radius_m
	for side in ["L","R"]:
		var hip: Vector3 = m.rest["Thigh"+side]
		var pose: Transform3D = belt.affine_inverse()*m.pose_space.get_bone_global_pose(m.ids["Thigh"+side])
		var left: bool = side=="L"
		for r in range(1,H):
			var y := rest[r*W].y
			var f := 1.-smoothstep(.766,1.006,y)
			var rotation := Basis.IDENTITY.slerp(pose.basis,1.-smoothstep(.82,1.012,y))
			var origin := Vector3((.074 if left else -.099)+(.047 if left else -.027)*clampf((.96-y)/.23,0.,1.),y,-.005 if left else .005+.034*f)
			var center: Vector3 = origin.lerp(pose*(origin-hip)+base,f)
			for c in W:
				var i := r*W+c
				var normal := rotation*normals[i]
				var dist := normals[i].dot(center-origin)
				var push := smoothstep(.0,.038,dist)
				var depth := absf(normals[i].z)
				var radius := thigh_radius+.009*depth+push*(.005+.022*depth)
				if dist<0.: normal=normals[i]
				if absf(normals[i].x)>.4 and normals[i].x*(1. if left else -1.)<0.:
					radius = inner_radius
				if normals[i].z>.45 and (1. if left else -1.)*normals[i].x>=-.07:
					var lift := smoothstep(.26,1.13,atan2(-pose.basis.y.z,pose.basis.y.y))
					var area := smoothstep(.64,.89,normals[i].z)
					var pressure := smoothstep(.71,.89,y)*area
					normal=normal.lerp(pose.basis*normals[i],pressure*lift*.98).normalized()
					radius += pressure*lift*(.038 if not left else .025+.019*smoothstep(.83,.99,normals[i].z))
				var plane := Vector4(normal.x,normal.y,normal.z,normal.dot(center)+radius)
				if left: faces[i]=plane
				else: other[i]=plane

func project(i: int,plane: Vector4) -> void:
	var n := Vector3(plane.x,plane.y,plane.z)
	var d := plane.w-n.dot(pos[i])
	if d>0.:
		pos[i] += d*n
		last[i] += d*n*.95

# A skirt traps some of the relative airflow through the hem. Work in
# belt space. Surface incidence and local velocity control each pleat.
var draft := 0.
var extra_airflow := true
var frame_lift := 0.
var prior_descent := 0.
var up := Vector3.UP

func wind(i:int,v:Vector3,h:float) -> Vector3:
	var along := pos[i]-pos[i-W]
	var across := pos[around(i,1)]-pos[around(i,-1)]
	var face := along.cross(across).normalized()
	if face.dot(normals[i])<0.: face=-face
	var exposure := clampf(face.dot(up),0.,1.)
	var opening := smoothstep(.24,1.,float(i/W)/(H-1))
	var speed := clampf(draft-v.dot(up)/h*.45,0.,9.)
	var pressure := speed*speed*(.38+.62*exposure)*opening
	if not extra_airflow:
		return (face*2.25+up*1.55)*pressure
	# The open hem vents as it rises. Let the lower pleats fill first,
	# with limited lift near the original hem and no lift at the waist.
	var rise := (pos[i]-rest[i]).dot(up)
	var lift := 2.35*(1.-smoothstep(.062,.124,rise))
	return (face*2.58+up*lift)*pressure+up*frame_lift*opening

func step(m,dt: float,descent:=0.) -> void:
	var belt: Transform3D = m.pose_space.get_bone_global_pose(m.ids.Pelvis)
	var world: Transform3D = m.rig.global_transform*belt
	var rest_hip: Vector3 = m.rest.Pelvis
	var move := world.affine_inverse()*prev
	var mass_inverse: float = 1./material.mass_ratio
	var wind_gain: float = material.wind_gain*mass_inverse
	var inertia_gain: float = material.inertia_gain
	var damping: float = material.damping_per_s
	if pos.is_empty() or dt<=0. or dt>.09 or move.origin.length()>.44:
		pos=rest.duplicate()
		last=rest.duplicate()
		prev_step=0.
		return_load=0.
		draft=0.
		frame_lift=0.
		prior_descent=descent
	elif prev_step>0.:
		for i in range(W,N):
			var rel := pos[i]-rest_hip
			var inertia := (((move.basis*rel-rel)*.13+move.origin*.08)*inertia_gain).limit_length(.024)
			pos[i]+=inertia
			last[i]+=inertia
	prev=world
	body(m,belt)
	var sub := clampi(ceili(90.*dt),1,9)
	var h := clampf(dt/sub,.001,.012)
	up=world.basis.inverse()*Vector3.UP
	var gravity := -up*9.81
	var acceleration := clampf((descent-prior_descent)/maxf(dt,.004),-24.,24.)
	prior_descent=descent
	for it in sub:
		# Pressure vents through the open hem at high descent
		# speeds. Keep long falls from inverting the pleats.
		var target := clampf(descent,0.,5.9)
		draft=lerpf(draft,target,1.-exp(-h*(21. if target>draft else 12.)))
		if draft<.002: draft=0.
		if extra_airflow:
			# In the falling character frame, the cloth briefly lags a
			# change in vertical speed, then settles as the airflow decays.
			var inertial := .25*acceleration*smoothstep(.12,2.20,draft)
			frame_lift=lerpf(frame_lift,inertial,1.-exp(-h*19.))
		for i in range(W,N):
			var v := (pos[i]-last[i])*(h/maxf(h*.25,prev_step))
			last[i]=pos[i]
			var force := gravity+(rest[i]-pos[i])*((470.+support[i]*1400.)*mass_inverse)
			if draft>0. and i>=W*3: force+=wind(i,v,h)*wind_gain
			pos[i]+=v.limit_length(4.*h)*exp(-damping*h)+force*h*h
		for repeat in 2:
			for e in edges:
				var i := int(e.x)
				var k := int(e.y)
				var d := pos[k]-pos[i]
				# Folded circumference has slack. Only horizontal chords
				# open in the draft, never the waistband or the warp.
				var span := e.z
				if draft>0. and i/W==k/W:
					span*=1.+minf(.18,draft*draft*.006)*smoothstep(.35,1.,float(i/W)/(H-1))
				d *= (1.-span/maxf(.00001,d.length()))*e.w
				if k<W: pos[i]+=d
				else:
					pos[i]+=d*.5
					pos[k]-=d*.5
			for i in range(W,N):
				# A folded tube resists inward collapse on the unloaded side.
				var n := normals[i]
				var crush := n.dot(rest[i]-pos[i])-.008
				if crush>0.:
					pos[i]+=n*crush*.68
					last[i]+=n*crush*.62
				# Let the outer pleats yield under the right sleeve before enforcing leg clearance.
				if n.x<-.55:
					var yield_m: float = .029*m.hip_pressure*smoothstep(.55,.94,-n.x)
					yield_m+=.10*return_load*smoothstep(.80,.99,-n.x)*smoothstep(.73,.89,rest[i].y)
					var inset := maxf(0.,rest[i].x+yield_m-pos[i].x)
					pos[i].x+=inset*.66
					last[i].x+=inset*.60
				if leg_contact:
					project(i,faces[i])
					project(i,other[i])
				var gear := Aoi.push(pos[i], true)
				pos[i]+=gear
				last[i]+=gear*.86
		prev_step=h
	for i in N:
		var frame := Transform3D(belt.basis,belt*(pos[i]-rest_hip)-belt.basis*rest[i])
		cloth_frames[i]=frame
		set_bone_pose_position(i,frame.origin)
		set_bone_pose_rotation(i,frame.basis.get_rotation_quaternion())
