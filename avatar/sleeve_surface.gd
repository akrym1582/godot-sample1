extends RefCounted
## A single simulated material surface per sleeve. The rendered shell and
## its turned lining load the same interpolation weights for each pair.
const Source = "res://avatar/cloth/traveler-continuous-study.json"
const Cuff = preload("res://avatar/cuff.gd")
const Saya = preload("res://avatar/aoi.gd")
const WEIGHT_MAX := 65535.

var rest := PackedVector3Array()
var pos := PackedVector3Array()
var previous := PackedVector3Array()
var inverse_mass := PackedFloat32Array()
var pin_sites := PackedInt32Array()
var source_joints: Array[PackedInt32Array] = []
var source_weights: Array[PackedFloat32Array] = []
var cuff_sites := PackedByteArray()
var pin_lookup := {}
var arm_plane := PackedVector3Array()
var arm_normal := PackedVector3Array()
var arm_weight := PackedFloat32Array()
var arm_target := PackedVector3Array()
var skirt_width := PackedFloat32Array()
var smooth_normals := PackedVector3Array()
var rest_contact_center := PackedVector3Array()
var rest_contact_normal := PackedVector3Array()
var upper_contact := PackedByteArray()
var rest_smooth: Array[Basis] = []
var steps_by_side: Array[PackedVector3Array] = []
var bends_by_side: Array[PackedVector3Array] = []
var gap_by_side: Array[PackedVector3Array] = []
var stable_down := Vector3.DOWN
var billow := 0.
var anchors := PackedInt32Array()
var reach := PackedFloat32Array()
var neighbor_limit: Array[PackedVector2Array] = []
var triangles := PackedInt32Array()
var basis_pair := PackedVector2Array()
var area_by_node := PackedFloat32Array()
var target := PackedVector3Array()
var active_range: Array[Vector2i] = []
var binding: Dictionary
var start: int
var last_step := 0.0
var step_usec := 0

func _init(data: Dictionary, first_bind: int) -> void:
	start = first_bind
	binding = {"near": data.near, "far": data.far}
	for panel in data.panels:
		add_panel(panel)
	target.resize(rest.size())
	arm_plane.resize(rest.size())
	arm_normal.resize(rest.size())
	arm_weight.resize(rest.size())
	arm_target.resize(rest.size())
	skirt_width.resize(rest.size())
	smooth_normals.resize(rest.size())
	rest_contact_center.resize(rest.size())
	rest_contact_normal.resize(rest.size())
	var rest_normals := PackedVector3Array()
	rest_normals.resize(rest.size())
	normals(rest,rest_normals)
	for i in rest.size():
		rest_smooth.append(smooth_basis(rest,rest_normals,i).transposed())
	source_joints.resize(rest.size())
	source_weights.resize(rest.size())
	pos.resize(rest.size())
	previous.resize(rest.size())

func add_panel(panel: Dictionary) -> void:
	var offset := rest.size()
	for idx in panel.rest.size():
		var p: Array = panel.rest[idx]
		rest.append(Vector3(p[0],p[1],p[2]))
		pin_sites.append(int(panel.pin_sites[idx]))
		inverse_mass.append(0.0 if pin_sites[-1]>=0 else 1.0)
		cuff_sites.append(int(panel.cuff[idx]))
		area_by_node.append(0.)
		basis_pair.append(Vector2.ZERO)
		neighbor_limit.append(PackedVector2Array())
		var measure: Array = panel.reach[idx]
		anchors.append(offset+int(measure[0]))
		reach.append(float(measure[1])*1.03+.005)
	active_range.append(Vector2i(offset,rest.size()))
	var sharing := {}
	var panel_edges := PackedVector3Array()
	var panel_bends := PackedVector3Array()
	for i in range(0,panel.triangles.size(),3):
		var a := offset+int(panel.triangles[i])
		var b := offset+int(panel.triangles[i+1])
		var c := offset+int(panel.triangles[i+2])
		triangles.append_array(PackedInt32Array([a,b,c]))
		for ordering: Vector3i in [Vector3i(a,b,c),Vector3i(b,c,a),Vector3i(c,a,b)]:
			var k := ordering.x
			var u := ordering.y
			var v := ordering.z
			var size := (rest[u]-rest[k]).cross(rest[v]-rest[k]).length_squared()
			if size>area_by_node[k]:
				area_by_node[k]=size
				basis_pair[k]=Vector2(u,v)
			var edge := Vector2i(mini(k,u),maxi(k,u))
			if sharing.has(edge):
				var other: int = sharing[edge]
				panel_bends.append(Vector3(v,other,rest[v].distance_to(rest[other])))
			else:
				sharing[edge]=v
				var length := rest[k].distance_to(rest[u])
				panel_edges.append(Vector3(k,u,length))
				var slack := length*1.065+.001
				neighbor_limit[k].append(Vector2(u,slack))
				neighbor_limit[u].append(Vector2(k,slack))
	steps_by_side.append(panel_edges)
	bends_by_side.append(panel_bends)
	var gaps := PackedVector3Array()
	for edge in panel.get("separation",[]):
		gaps.append(Vector3(int(edge[0])+offset,int(edge[1])+offset,edge[2]))
	gap_by_side.append(gaps)
	for i in range(offset,rest.size()):
		pin_lookup[int(panel.native_sites[i-offset])]=i

func remember_native_skin(vertex: int, native_joints: PackedInt32Array, native_weights: PackedFloat32Array) -> void:
	var i: int = pin_lookup.get(vertex,-1)
	if i>=0:
		source_joints[i]=native_joints
		source_weights[i]=native_weights

func bind_mesh(near: bool, joints: PackedInt32Array, weights: PackedFloat32Array) -> void:
	for entry in binding["near" if near else "far"]:
		var index := PackedInt32Array([start+int(entry[2]),start+int(entry[3]),start+int(entry[4])])
		var w0 := float(entry[5])/WEIGHT_MAX
		var w1 := float(entry[6])/WEIGHT_MAX
		var share := PackedFloat32Array([w0,w1,maxf(0.,1.-w0-w1)])
		for vertex in [int(entry[0]),int(entry[1])]:
			for slot in 8:
				joints[vertex*8+slot]=index[mini(slot,2)]
				weights[vertex*8+slot]=share[slot] if slot<3 else 0.

func tick(frames: Array[Transform3D], belt: Transform3D, cuff: Array[Transform3D], shoulders: Array[Vector3],
		hands: Array[Transform3D], bind_shoulders: Array[Vector3], rate: float, move: Transform3D, down: Vector3, reset: bool, draft: float, skirt: Callable) -> void:
	var began := Time.get_ticks_usec()
	var inv := belt.affine_inverse()
	if upper_contact.is_empty(): set_rest_contacts(bind_shoulders)
	stable_down=down
	billow=lerpf(billow,smoothstep(.6,5.5,draft),1.-exp(-rate*9.))
	var passes := clampi(ceili(rate*90.-.001),1,5)
	var h := clampf(rate/passes,.001,.017)
	for side in active_range.size():
		var part := active_range[side]
		var side_edges := steps_by_side[side]
		var side_bends := bends_by_side[side]
		var gap_edges := gap_by_side[side]
		var arm: Transform3D = frames[23 if side==0 else 4]
		var elbow: Vector3 = cuff[side]*Cuff.ELBOW[side]
		var wrist: Vector3 = cuff[side]*Cuff.WRIST[side]
		var hand := hands[side].origin-hands[side].basis.y*.118
		var outward := belt.basis.x*(1. if side==0 else -1.)
		for i in range(part.x,part.y):
			target[i]=cuff[side]*rest[i]
			if arm_weight[i]>0.:
				var driver := arm if upper_contact[i] else cuff[side]
				var center := driver*rest_contact_center[i]
				arm_normal[i]=driver.basis*rest_contact_normal[i]
				arm_plane[i]=center+arm_normal[i]*(.071 if upper_contact[i] else .057)
			if arm_weight[i]>0. or pin_sites[i]>=0:
				arm_target[i]=Vector3.ZERO
				for k in source_joints[i].size():
					arm_target[i]+=(frames[source_joints[i][k]]*rest[i])*source_weights[i][k]
			if pin_sites[i]>=0 and not source_joints[i].is_empty():
				target[i]=arm_target[i]
			if reset and arm_weight[i]>.25 and not source_joints[i].is_empty():
				arm_target[i]=arm_target[i].lerp(target[i],.25 if cuff_sites[i] else 0.)
			if reset:
				# Start close to the authored standing drape and the current
				# cuff. The cloth can relax away from this initial estimate.
				pos[i]=(belt*rest[i]).lerp(target[i],.35 if cuff_sites[i] else .06)
				if inverse_mass[i]==0.:
					pos[i]=target[i]
				elif arm_weight[i]>.25 and not source_joints[i].is_empty():
					pos[i]=arm_target[i]
				previous[i]=pos[i]
			else:
				pos[i]=move*pos[i]
				previous[i]=move*previous[i]
		for substep in passes:
			for i in range(part.x,part.y):
				if inverse_mass[i]==0.:
					pos[i]=target[i]
					continue
				var step_before := last_step if substep==0 else h
				var v := (pos[i]-previous[i])*(h/maxf(h*.5,step_before))
				previous[i]=pos[i]
				var wind := clampf(draft,0.,6.)
				var force := down*(9.81-wind*wind*.23)+outward*wind*.43
				pos[i]+=v.limit_length(15.*h)*exp(-5.7*h)+force*h*h
			for i in range(part.x,part.y):
				var probe := inv*pos[i]
				skirt_width[i]=skirt.call(probe,side) if probe.y>.66 and probe.y<1.005 and absf(probe.z)<.31 else 0.
			for sweep in 8:
				for index in side_edges.size():
					constrain(side_edges[index if sweep%2==0 else side_edges.size()-index-1],1.)
				if sweep%2==0:
					for link in side_bends:
						constrain(link,.24)
					for gap in gap_edges:
						if pos[int(gap.x)].distance_squared_to(pos[int(gap.y)])<gap.z*gap.z:
							constrain(gap,.64)
				if sweep==1 or sweep==4 or sweep==6:
					for i in range(part.x,part.y):
						if inverse_mass[i]==0.: continue
						var leg := pos[i]-pos[anchors[i]]
						var trim := leg.limit_length(reach[i])-leg
						pos[i]+=trim
						previous[i]+=trim*.92
				if sweep<7:
					for i in range(part.x,part.y):
						if inverse_mass[i]==0.: continue
						contact(i,shoulders[side],elbow,wrist,hand,inv,belt,side)
			limit_extension(side_edges)
			finish_arm_contact(part,shoulders[side],elbow,wrist)
	last_step=h
	normals(pos,smooth_normals)
	for i in rest.size():
		var patch := smooth_basis(pos,smooth_normals,i)*rest_smooth[i]
		var turn := patch if patch.determinant()>.5 else belt.basis
		frames[start+i]=Transform3D(turn,pos[i]-turn*rest[i])
	step_usec=Time.get_ticks_usec()-began

func set_rest_contacts(shoulders: Array[Vector3]) -> void:
	upper_contact.resize(rest.size())
	for side in active_range.size():
		var elbow: Vector3 = Cuff.ELBOW[side]
		var wrist: Vector3 = Cuff.WRIST[side]
		for i in range(active_range[side].x,active_range[side].y):
			var upper := Geometry3D.get_closest_point_to_segment(rest[i],shoulders[side],elbow)
			var lower := Geometry3D.get_closest_point_to_segment(rest[i],elbow,wrist)
			upper_contact[i]=int(upper.distance_squared_to(rest[i])<lower.distance_squared_to(rest[i]))
			rest_contact_center[i]=upper if upper_contact[i] else lower
			var radial := rest[i]-rest_contact_center[i]
			arm_weight[i]=1.-smoothstep(.092,.163,radial.length())
			rest_contact_normal[i]=radial.normalized()

func limit_extension(links: PackedVector3Array) -> void:
	for sweep in 6:
		for index in links.size():
			var link := links[index if sweep%2==0 else links.size()-index-1]
			var cap := link.z*1.022+.00055
			if pos[int(link.x)].distance_squared_to(pos[int(link.y)])>cap*cap:
				constrain(Vector3(link.x,link.y,cap),1.,.57)

func finish_arm_contact(part: Vector2i, shoulder: Vector3, elbow: Vector3, wrist: Vector3) -> void:
	for i in range(part.x,part.y):
		if arm_weight[i]<.60 or inverse_mass[i]==0.: continue
		var near := Geometry3D.get_closest_point_to_segment(pos[i],shoulder,elbow)
		var far := Geometry3D.get_closest_point_to_segment(pos[i],elbow,wrist)
		var upper := near.distance_squared_to(pos[i])<far.distance_squared_to(pos[i])
		var center := near if upper else far
		var radial := pos[i]-center
		var minimum := .074 if upper else .059
		var amount := clampf(minimum-radial.dot(arm_normal[i]),0.,.024)
		var push := arm_normal[i]*amount
		pos[i]+=push
		previous[i]+=push

func constrain(edge: Vector3, gain: float, correction_memory := 0.) -> void:
	var a := int(edge.x)
	var b := int(edge.y)
	var mobility := inverse_mass[a]+inverse_mass[b]
	if mobility==0.: return
	var delta := pos[b]-pos[a]
	var length := delta.length()
	if length<.0001: return
	var push := delta*(gain*(1.-edge.z/length)/mobility)
	pos[a]+=push*inverse_mass[a]
	pos[b]-=push*inverse_mass[b]
	if correction_memory>0.:
		previous[a]+=push*inverse_mass[a]*correction_memory
		previous[b]-=push*inverse_mass[b]*correction_memory

func contact(i: int, shoulder: Vector3, elbow: Vector3, wrist: Vector3, hand: Vector3,
		inv: Transform3D, belt: Transform3D, side: int) -> void:
	var p := pos[i]
	var depth := maxf(0.,.823-rest[i].y)
	if depth>.035:
		# Allow the hanging return to rise in descent and settle below
		# the opening as the draft fades.
		var allowed := wrist+stable_down*(depth*lerpf(.69,.26,billow)-.031)
		var over := (allowed-p).dot(stable_down)
		p+=stable_down*clampf(over*.42,0.,.045)*smoothstep(.035,.135,depth)
	if cuff_sites[i]:
		# The sewn cuff opening may slide and rotate. This bound is soft and
		# only acts when the living forearm is pulling away from the opening.
		var over := p-target[i]
		p+=(over.limit_length(.023)-over)*.41
	if arm_weight[i]>.0:
		p+=arm_normal[i]*maxf(0.,(arm_plane[i]-p).dot(arm_normal[i]))*arm_weight[i]*.80
		if not source_joints[i].is_empty():
			var separation := p-arm_target[i]
			var reach := .018+.075*(1.-arm_weight[i])
			p+=(separation.limit_length(reach)-separation)*arm_weight[i]*.54
	p=outside(p,shoulder,elbow,.060)
	p=outside(p,elbow,wrist,.047)
	p=outside(p,wrist,hand,.044)
	var local := inv*p
	if local.y>.58 and local.y<1.42:
		var width := lerpf(.160,.126,smoothstep(.86,1.28,local.y))
		var x := width*sqrt(maxf(0.,1.-pow(local.z/.172,2.)))
		x=maxf(x,skirt_width[i]*.91)
		if side==0:
			local.x=maxf(local.x,x)
			local+=Saya.push(local)*.60
		else:
			local.x=minf(local.x,-x)
	var delta := (belt*local-pos[i]).limit_length(.035)
	if delta.length_squared()>1e-8:
		var available := 1.
		for neighbor in neighbor_limit[i]:
			var point := pos[int(neighbor.x)]
			var separation := pos[i]-point
			if (separation+delta).length_squared()<=neighbor.y*neighbor.y: continue
			var growth := separation.normalized().dot(delta)
			if growth>0.:
				var slack := maxf(.0045,neighbor.y-separation.length())
				available=minf(available,slack/growth)
		delta*=maxf(available,.63*arm_weight[i])
	pos[i]+=delta
	previous[i]+=delta*.96

func outside(p: Vector3, a: Vector3, b: Vector3, radius: float) -> Vector3:
	var nearest := Geometry3D.get_closest_point_to_segment(p,a,b)
	var gap := p-nearest
	var length := gap.length()
	if length>=radius or length<.00001: return p
	return nearest+gap*(radius/length)

func basis(points: PackedVector3Array, i: int) -> Basis:
	var pair := basis_pair[i]
	var x := (points[int(pair.x)]-points[i]).normalized()
	var z := x.cross(points[int(pair.y)]-points[i]).normalized()
	return Basis(x,z.cross(x),z)

func normals(points: PackedVector3Array, sums: PackedVector3Array) -> void:
	sums.fill(Vector3.ZERO)
	for index in range(0,triangles.size(),3):
		var a := triangles[index]
		var b := triangles[index+1]
		var c := triangles[index+2]
		var n := (points[b]-points[a]).cross(points[c]-points[a])
		sums[a]+=n
		sums[b]+=n
		sums[c]+=n

func smooth_basis(points: PackedVector3Array, sums: PackedVector3Array, i: int) -> Basis:
	var n := sums[i].normalized()
	var x := (points[int(basis_pair[i].x)]-points[i]).slide(n).normalized()
	return Basis(x,n.cross(x),n) if n.length_squared()>.5 and x.length_squared()>.5 else basis(points,i)
