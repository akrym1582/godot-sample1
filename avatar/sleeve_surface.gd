extends RefCounted
## A single simulated material surface per sleeve. The rendered shell and
## its turned lining load the same interpolation weights for each pair.
const Rates = preload("res://avatar/sleeve_rates.gd")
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
var opening_boundary: bool
var cut_study := false
var local_folds := false
var strain_rates := false
const SoftProbe = preload("res://avatar/sleeve_soft_probe.gd")
var probe: SoftProbe
var coupled := false
var sweep_arm := false
var local_arm := false
var panels := []
var native_enabled := false
# Metres, shoulder-to-elbow and elbow-to-wrist. The conservative taper
# covers the standing Traveler skin sections plus clearance. The palm
# sweep and waist, skirt and scabbard contacts use the accepted geometry.
const ARM_TAPER := [Vector2(.052,.043),Vector2(.042,.033)]
var arm_fit := false
var loose_fold := false
var rest_arm_radius := PackedFloat32Array()
var upper_fit := false
var upper_drape := false
var upper_flex := false
var crown_flex := PackedFloat32Array()
var crown_contact := PackedFloat32Array()
var worn := PackedVector3Array()
var sync_contact := false
var prior_limbs := [PackedVector3Array(), PackedVector3Array()]
var prior_axes := PackedVector3Array()
var prior_belt := Transform3D.IDENTITY
var fit_supports := false
var jolt_folds := false
var support_shift := 0.
var support_error := 0.
var adjusted_error := 0.
var previous_wrist:=[Vector3.ZERO,Vector3.ZERO]
var previous_carrier := Vector3.ZERO
var relative_surface := PackedVector3Array()
var audit: Callable
var plane_offset := PackedFloat32Array()
var motion := PackedVector3Array()
var start_pose := PackedVector3Array()
var hinges_by_side: Array = []
var intrinsic := false
var material_points := PackedVector3Array()
var material_area := PackedFloat32Array()
var material_rim := PackedVector3Array()
var face_ranges: Array[Vector2i] = []
var folded_by_side: Array[PackedFloat32Array] = []
var cut_offset := PackedVector3Array()
var draw_change: Dictionary
var crown_band := PackedFloat32Array()
var last_support := PackedVector3Array()
var source_vertices: Dictionary
var opening_nodes: Array[PackedInt32Array] = []
var opening_paths: Array[PackedVector2Array] = []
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
var extension_limits: Array[PackedVector3Array] = []
var contact_normals := PackedVector3Array()
var hang_depth := PackedFloat32Array()
var hang_gain := PackedFloat32Array()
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
var sweep_faces := false
var packaged_bag := false
var rim_loops: Array[PackedInt32Array] = []
var fitted_bind := PackedVector3Array()
var rebound_pairs := 0
var transfer_steps := 0
var binding: Dictionary
var start: int
var last_step := 0.0
var step_usec := 0

func _init(data: Dictionary, first_bind: int, opening_study := false, native_bag := false) -> void:
	packaged_bag = native_bag
	var args := OS.get_cmdline_user_args()
	arm_fit = packaged_bag and args.has("--fitted-sleeve-arm")
	loose_fold = packaged_bag and args.has("--relaxed-sleeve-fold")
	upper_fit = packaged_bag and args.has("--fitted-upper-sleeve")
	upper_drape = packaged_bag and args.has("--upper-sleeve-predrape")
	upper_flex = packaged_bag and args.has("--upper-sleeve-flex")
	start = first_bind
	opening_boundary = opening_study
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
	contact_normals.resize(rest.size())
	rest_contact_center.resize(rest.size())
	rest_contact_normal.resize(rest.size())
	var rest_normals := PackedVector3Array()
	rest_normals.resize(rest.size())
	normals(rest,rest_normals)
	for i in rest.size():
		rest_smooth.append(smooth_basis(rest,rest_normals,i).transposed())
	source_joints.resize(rest.size())
	source_weights.resize(rest.size())
	last_support.resize(rest.size())
	pos.resize(rest.size())
	previous.resize(rest.size())
	strain_rates=local_folds and (packaged_bag or "--strain-rates" in OS.get_cmdline_user_args())
	if strain_rates:
		if not packaged_bag and ("--stock-soft" in OS.get_cmdline_user_args() or "--native-sleeve" in OS.get_cmdline_user_args()):
			probe=SoftProbe.new()
		coupled=not probe and (packaged_bag or "--coupled-sleeve" in OS.get_cmdline_user_args())
		sweep_arm=coupled and (packaged_bag or "--swept-arm" in OS.get_cmdline_user_args())
		local_arm=sweep_arm and (packaged_bag or "--arm-local" in OS.get_cmdline_user_args())
		native_enabled=local_arm and (packaged_bag or "--native-panel" in OS.get_cmdline_user_args())
		sync_contact=native_enabled and (packaged_bag or "--sync-contact" in OS.get_cmdline_user_args())
		fit_supports=native_enabled and (packaged_bag or "--fit-supports" in OS.get_cmdline_user_args())
		jolt_folds=native_enabled and (packaged_bag or "--jolt-folds" in OS.get_cmdline_user_args())
		if native_enabled and (packaged_bag or ("--pocket-sleeves" in OS.get_cmdline_user_args() and "--surface-fit" in OS.get_cmdline_user_args())):
			for i in rest.size(): fitted_bind.append(rest[i]+cut_offset[i])
			var edits = data.far_rebind if packaged_bag else JSON.parse_string(FileAccess.get_file_as_string("res://art/cloth/pocket-oriented.json"))
			# The front and lining share weights. Keep the original pair IDs.
			for edit in edits:
				var row: Array = binding.far[int(edit[0])]
				assert(row[0]==edit[1] and row[1]==edit[2])
				binding.far[int(edit[0])]=row.slice(0,2)+binding.near[int(edit[3])].slice(2)
				rebound_pairs+=1
		sweep_faces=sync_contact and jolt_folds and not rim_loops[0].is_empty() and (packaged_bag or "--face-sweep" in OS.get_cmdline_user_args())
		if sync_contact: prior_axes.resize(rest.size())
		if sweep_arm: relative_surface.resize(rest.size())
		plane_offset.resize(rest.size())
		motion.resize(rest.size())
		start_pose.resize(rest.size())

func material_length(a: int, b: int) -> float:
	if not cut_study: return rest[a].distance_to(rest[b])
	return (rest[a]+cut_offset[a]).distance_to(rest[b]+cut_offset[b])

func add_panel(panel: Dictionary) -> void:
	cut_study=panel.has("cut")
	intrinsic=cut_study and panel.cut.has("metric")
	var metric: Dictionary = panel.cut.metric if intrinsic else (panel.cut if cut_study else panel)
	local_folds=metric.has("hinges")
	if intrinsic:
		for v in metric.material: material_points.append(Vector3(v[0],v[1],v[2]))
		material_area.append_array(PackedFloat32Array(metric.area))
	if cut_study:
		for v in panel.cut.offset: cut_offset.append(Vector3(v[0],v[1],v[2]))
		for height in panel.cut.heights: crown_band.append(smoothstep(1.267,1.390,height))
		if panel.cut.has("near"): draw_change=panel.cut
	var offset := rest.size()
	for idx in panel.rest.size():
		var p: Array = panel.rest[idx]
		rest.append(Vector3(p[0],p[1],p[2]))
		pin_sites.append(int(panel.pin_sites[idx]))
		cuff_sites.append(int(panel.cuff[idx]))
		var mobility := float(metric.mobility[idx]) if local_folds else 1.0
		inverse_mass.append(0.0 if pin_sites[-1]>=0 else mobility)
		var depth := maxf(0.,.823-rest[-1].y)
		hang_depth.append(depth)
		hang_gain.append(smoothstep(.035,.135,depth))
		opening_paths.append(PackedVector2Array())
		area_by_node.append(0.)
		basis_pair.append(Vector2.ZERO)
		neighbor_limit.append(PackedVector2Array())
		var measure: Array = metric.reach[idx]
		anchors.append(offset+int(measure[0]))
		reach.append(float(measure[1])*1.03+.005)
	var cuff_loop := PackedInt32Array()
	if packaged_bag or (OS.get_cmdline_user_args().has("--pocket-sleeves") and OS.get_cmdline_user_args().has("--rim-contact")):
		for entry in panel.rings[-1]:
			var node := offset+int(entry)
			if cuff_sites[node] and not cuff_loop.has(node): cuff_loop.append(node)
	rim_loops.append(cuff_loop)
	active_range.append(Vector2i(offset,rest.size()))
	if intrinsic:
		material_rim.resize(rest.size())
		for sample in metric.supports:
			material_rim[offset+int(sample[0])]=Vector3(sample[1],sample[2],sample[3])
		face_ranges.append(Vector2i(triangles.size()/3,material_area.size()))
	var opening := PackedInt32Array()
	if opening_boundary:
		var routes: Array = metric.routes if cut_study else panel.opening
		for rim in routes:
			var node := offset+int(rim[0])
			opening.append(node)
			inverse_mass[node]=0.
			for path in rim[1]:
				opening_paths[node].append(Vector2(offset+int(path[0]),float(path[1])*1.03+.005))
	opening_nodes.append(opening)
	var sharing := {}
	var panel_edges := PackedVector3Array()
	var folded := PackedFloat32Array()
	var panel_bends := PackedVector3Array()
	var hinges: Array[Vector4i] = []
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
				if local_folds: hinges.append(Vector4i(k,u,v,other))
				var bend_length := material_length(v,other)
				if local_folds:
					bend_length=metric.hinges[panel_bends.size()]
				panel_bends.append(Vector3(v,other,bend_length))
			else:
				sharing[edge]=v
				var chord := material_length(k,u)
				var length := material_points[k].distance_to(material_points[u]) if intrinsic else chord
				if intrinsic: folded.append(minf(chord,length))
				panel_edges.append(Vector3(k,u,length))
				var slack := length*1.065+.001
				neighbor_limit[k].append(Vector2(u,slack))
				neighbor_limit[u].append(Vector2(k,slack))
	folded_by_side.append(folded)
	steps_by_side.append(panel_edges)
	var caps := panel_edges.duplicate()
	for i in caps.size():
		caps[i].z=caps[i].z*1.022+.00055
	extension_limits.append(caps)
	bends_by_side.append(panel_bends)
	hinges_by_side.append(hinges)
	var gaps := PackedVector3Array()
	for edge in panel.get("separation",[]):
		var a := int(edge[0])+offset
		var b := int(edge[1])+offset
		var extra := .011 if maxf(rest[a].y,rest[b].y)<.90 else 0.
		gaps.append(Vector3(a,b,float(edge[2])+extra))
	gap_by_side.append(gaps)
	for i in range(offset,rest.size()):
		pin_lookup[int(panel.native_sites[i-offset])]=i

func remember_native_skin(vertex: int, native_joints: PackedInt32Array, native_weights: PackedFloat32Array) -> void:
	var i: int = pin_lookup.get(vertex,-1)
	if i>=0:
		source_joints[i]=native_joints
		source_weights[i]=native_weights

func bind_mesh(near: bool, joints: PackedInt32Array, weights: PackedFloat32Array, verts: PackedVector3Array) -> void:
	var lod := "near" if near else "far"
	var pair := 0
	if cut_study: source_vertices[lod]=verts.duplicate()
	for entry in binding[lod]:
		if cut_study:
			var change: Array = draw_change[lod][pair]
			var shift := Vector3(change[0],change[1],change[2])*.00001
			verts[int(entry[0])]+=shift
			verts[int(entry[1])]+=shift
			pair+=1
		if local_folds:
			for vertex in [int(entry[0]),int(entry[1])]:
				for slot in 8:
					joints[vertex*8+slot]=start+int(entry[2+slot])
					weights[vertex*8+slot]=float(entry[10+slot])/WEIGHT_MAX
			continue
		var index := PackedInt32Array([start+int(entry[2]),start+int(entry[3]),start+int(entry[4])])
		var w0 := float(entry[5])/WEIGHT_MAX
		var w1 := float(entry[6])/WEIGHT_MAX
		var share := PackedFloat32Array([w0,w1,maxf(0.,1.-w0-w1)])
		for vertex in [int(entry[0]),int(entry[1])]:
			for slot in 8:
				joints[vertex*8+slot]=index[mini(slot,2)]
				weights[vertex*8+slot]=share[slot] if slot<3 else 0.

func tick(frames: Array[Transform3D], belt: Transform3D, cuff: Array[Transform3D], shoulders: Array[Vector3],
		hands: Array[Transform3D], bind_shoulders: Array[Vector3], rate: float, move: Transform3D, down: Vector3, reset: bool,
		draft: float, airflow: bool, skirt: Callable, host: Node3D, world: Transform3D, palm_tips:=PackedVector3Array()) -> void:
	var began := Time.get_ticks_usec()
	var velocity := Vector3.ZERO
	if probe:
		if not reset: velocity=world.basis*(-move.origin)/rate
		world.origin=Vector3.ZERO
		if not probe.initialized:
			probe.attach(host,material_points,triangles,inverse_mass)
			reset=true
		probe.capsule(6,world*(belt*Vector3(0,.89,0)),world*(belt*Vector3(0,1.26,0)))
	var inv := belt.affine_inverse()
	if upper_contact.is_empty():
		set_rest_contacts(bind_shoulders)
		if native_enabled:
			if not ClassDB.class_exists("SleevePanel") or not opening_boundary:
				push_error("The explicit native study requires the panel extension and cut opening")
				host.get_tree().quit(1)
				return
			for k in active_range.size():
				var kernel=ClassDB.instantiate("SleevePanel")
				var folded := folded_by_side[k]
				if upper_drape:
					folded=folded.duplicate()
					for i in folded.size():
						var link: Vector3=steps_by_side[k][i]
						var a:=int(link.x)
						var b:=int(link.y)
						if crown_contact[a]>0. and crown_contact[b]>0.:
							folded[i]=minf(folded[i],worn[a].distance_to(worn[b]))
				var ok:bool=kernel.configure({"sweep":sweep_faces,"rim":rim_loops[k],"part":active_range[k],"span":face_ranges[k],"side":k,
					"arm_taper":PackedVector2Array(ARM_TAPER) if arm_fit else PackedVector2Array(),
					"free_fold":.35 if loose_fold else 1.,
					"crown_contact":crown_contact if upper_fit else PackedFloat32Array(),
					"crown_flex":crown_flex if upper_flex else PackedFloat32Array(),
					"reconcile":not packaged_bag and OS.get_cmdline_user_args().has("--reconcile-history"),
					"spread":material_points,"worn":worn if upper_drape else rest,"softness":1.5 if jolt_folds else 0.,
					"mass":inverse_mass,"reach":reach,"weight":arm_weight,"folded":folded,
					"areas":material_area,"radii":PackedFloat32Array(Saya.RADII),"blade":PackedVector3Array(Saya.POINTS),
					"anchors":anchors,"tri":triangles,"edges":steps_by_side[k],"hinges":hinges_by_side[k],
					"bends":bends_by_side[k],"gaps":gap_by_side[k]})
				if not ok or (packaged_bag and kernel.backend()!="panel-sweep-v1"):
					push_error("Incompatible native sleeve topology")
					host.get_tree().quit(1)
					return
				panels.append(kernel)
	stable_down=down
	var wind := clampf(draft,0.,6.) if airflow else 0.
	billow=lerpf(billow,smoothstep(.6,5.5,wind),1.-exp(-rate*9.))
	# Both airflow settings use the same subdivision for the same pose and descent.
	var substep_rate := 90. if draft>1.5 or move.basis.z.dot(Vector3.BACK)<.97 else 60.
	# During hard braking, inertia can move a free face through a
	# sizeable fraction of the forearm radius in one tick. Estimate
	# this risk at 60 Hz so switching display rates does not switch
	# the impact model. Vertical draft stays in the ordinary solver.
	var impact := 0.
	var swing:=[0.,0.]
	if local_arm:
		# Compare the wrist in a common translating frame. This sets
		# contact risk, never a position or velocity for the free hem.
		# Half to one forearm radius at the 60 Hz reference cadence.
		for si in 2:
			var here:Vector3=cuff[si]*Cuff.WRIST[si]
			if not reset:
				var change:float=here.distance_to(move.basis*previous_wrist[si])/(60.*rate)
				swing[si]=smoothstep(.0235,.047,change)
				if change>.047:
					substep_rate=maxf(substep_rate,120.)
			previous_wrist[si]=here
	if sweep_arm:
		var speed := -move.origin/rate if not reset else Vector3.ZERO
		if not reset:
			var acceleration := (speed-move.basis*previous_carrier).slide(down)/rate
			# Regular coasting changes speed by up to 42 m/s². It does not
			# warrant a new substep. Reserve it for a 1/3–1/2 radius jump.
			impact=smoothstep(.016,.024,acceleration.length()/3600.)
			if impact>0.: substep_rate=maxf(substep_rate,120.)
		previous_carrier=speed
	var passes := clampi(ceili(rate*substep_rate-.001),1,5)
	var h := clampf(rate/passes,.001,.017)
	var h2 := h*h
	var damping := exp(-5.7*h)
	# Solve all substeps in the translating frame, including the first
	# substep of a turn. Histories still encode inertial displacements.
	var travel := -move.origin if strain_rates and not reset else Vector3.ZERO
	var carrier := travel/passes
	var stretch_loss := 1.-exp(-19.*h)
	var bend_loss := 1.-exp(-34.*h)
	var hang := lerpf(.69,.26,billow)
	for side in active_range.size():
		var part := active_range[side]
		var side_edges := steps_by_side[side]
		var side_bends := bends_by_side[side]
		var gap_edges := gap_by_side[side]
		var arm: Transform3D = frames[23 if side==0 else 4]
		var elbow: Vector3 = cuff[side]*Cuff.ELBOW[side]
		var wrist: Vector3 = cuff[side]*Cuff.WRIST[side]
		var hand := palm_tips[side*4] if sweep_faces else hands[side].origin-hands[side].basis.y*.118
		var outward := belt.basis.x*(1. if side==0 else -1.)
		var force := (down*(9.81-wind*wind*.23)+outward*wind*.43)*h2
		if strain_rates:
			force=down*9.81*h2
		var shoulder := shoulders[side]
		var end_limb := PackedVector3Array()
		var origin_limb := PackedVector3Array()
		var end_normal := PackedVector3Array()
		var end_plane := PackedVector3Array()
		var old_belt := belt
		if sync_contact:
			end_limb=PackedVector3Array([shoulder,elbow,wrist,hand])
			if sweep_faces:
				for j in range(1,4): end_limb.append(palm_tips[side*4+j])
			if reset or prior_limbs[side].is_empty():
				origin_limb=end_limb
			else:
				old_belt=Transform3D(move.basis)*prior_belt
				for point in prior_limbs[side]: origin_limb.append(move.basis*point)
			prior_limbs[side]=end_limb
		var arm_bounds := capsule_bounds(shoulder,elbow,.060)
		var forearm_bounds := capsule_bounds(elbow,wrist,.047)
		var hand_bounds := capsule_bounds(wrist,hand,.044)
		var upper_edge_bounds := capsule_bounds(shoulder,elbow,.066)
		var lower_edge_bounds := capsule_bounds(elbow,wrist,.052)
		for i in range(part.x,part.y):
			target[i]=cuff[side]*rest[i]
			if arm_weight[i]>0.:
				var driver := arm if upper_contact[i] else cuff[side]
				var center := driver*rest_contact_center[i]
				arm_normal[i]=driver.basis*rest_contact_normal[i]
				var clearance := .071 if upper_contact[i] else .057
				if arm_fit: clearance=rest_arm_radius[i]+.008
				if upper_fit:
					clearance=lerpf(clearance,rest_arm_radius[i]+.004,crown_contact[i])
				arm_plane[i]=center+arm_normal[i]*clearance
				if sweep_arm:
					# Relative location of the previous arm surface after the
					# same frame change as this panel. No carry of free cloth.
					var old:=move*last_support[i]+travel
					relative_surface[i]=(arm_plane[i]-old)/passes if not reset else Vector3.ZERO
					last_support[i]=arm_plane[i]
			if arm_weight[i]>0. or pin_sites[i]>=0:
				arm_target[i]=Vector3.ZERO
				for k in source_joints[i].size():
					arm_target[i]+=(frames[source_joints[i][k]]*rest[i])*source_weights[i][k]
				if pin_sites[i]<0 and arm_weight[i]>0. and not source_joints[i].is_empty():
					var correction := (arm_plane[i]-arm_target[i]).dot(arm_normal[i])
					arm_target[i]+=arm_normal[i]*clampf(correction,0.,.025)*arm_weight[i]
			if pin_sites[i]>=0 and not source_joints[i].is_empty():
				target[i]=arm_target[i]
			if reset and arm_weight[i]>.25 and not source_joints[i].is_empty():
				arm_target[i]=arm_target[i].lerp(target[i],.25 if cuff_sites[i] else 0.)
			if reset:
				# Start close to the authored standing drape and the current
				# cuff. The cloth can relax away from this initial estimate.
				var starting := worn[i] if upper_drape else rest[i]
				pos[i]=(belt*starting).lerp(target[i],.35 if cuff_sites[i] else .06)
				if inverse_mass[i]==0.:
					pos[i]=target[i]
				elif arm_weight[i]>.25 and not source_joints[i].is_empty():
					pos[i]=arm_target[i]
					if upper_drape: pos[i]+=arm.basis*(worn[i]-rest[i])
				previous[i]=pos[i]
			else:
				pos[i]=move*pos[i]
				previous[i]=move*previous[i]
			if strain_rates:
				pos[i]+=travel
				previous[i]+=travel
				start_pose[i]=pos[i]
			if cut_study and not strain_rates and crown_band[i]>0. and arm_weight[i]>0.:
				# Advect the material over the arm only. The lower bag and
				# the underside of the rim have no such transport.
				if not reset and inverse_mass[i]>0.:
					var carried := (arm_target[i]-move*last_support[i])*crown_band[i]
					pos[i]+=carried
					previous[i]+=carried
				last_support[i]=arm_target[i]
		if opening_boundary:
			if intrinsic:
				for node in opening_nodes[side]:
					target[node]=cuff[side]*material_rim[node]
			fit_opening(opening_nodes[side],(wrist-elbow).normalized())
		if fit_supports:
			var band:Array=panels[side].supports(target)
			target=band[0]
			support_error=maxf(support_error,band[1])
			adjusted_error=maxf(adjusted_error,band[2])
			support_shift=maxf(support_shift,band[3])
		if sync_contact:
			end_normal=arm_normal.duplicate()
			end_plane=arm_plane.duplicate()
		if probe:
			probe.capsule(3*side,world*shoulder,world*elbow)
			probe.capsule(3*side+1,world*elbow,world*wrist)
			probe.capsule(3*side+2,world*wrist,world*hand)
			continue
		if strain_rates:
			for i in range(part.x,part.y):
				if inverse_mass[i]==0.:
					motion[i]=(target[i]-start_pose[i])/passes if not reset else Vector3.ZERO
					pos[i]=start_pose[i] if not reset else target[i]
					previous[i]=pos[i]
		for substep in passes:
			var sample_belt := belt
			var sample_inv := inv
			if sync_contact:
				var t := float(substep+1)/passes
				shoulder=origin_limb[0].lerp(end_limb[0],t)
				elbow=origin_limb[1].lerp(end_limb[1],t)
				wrist=origin_limb[2].lerp(end_limb[2],t)
				hand=origin_limb[3].lerp(end_limb[3],t)
				sample_belt=old_belt.interpolate_with(belt,t)
				sample_inv=sample_belt.affine_inverse()
				for i in range(part.x,part.y):
					if arm_weight[i]<=0.:continue
					arm_plane[i]=end_plane[i]-relative_surface[i]*(passes-substep-1)
					if not reset:
						arm_normal[i]=(move.basis*prior_axes[i]).lerp(end_normal[i],t).normalized()
					if substep==passes-1: prior_axes[i]=end_normal[i]
			var step_before := last_step if substep==0 else h
			var step_ratio := h/maxf(h*.5,step_before)
			if native_enabled:
				var air:=carrier
				if not airflow and draft>0.: air-=down*maxf(0.,carrier.dot(down))
				var limb_start := PackedVector3Array()
				if sweep_faces:
					for j in end_limb.size():
						limb_start.append(origin_limb[j].lerp(end_limb[j],float(substep)/passes))
				var prediction:Array=panels[side].predict(pos,previous,{
					"limb_start":limb_start,"target":target,"motion":motion,"normal":arm_normal,"plane":arm_plane,
					"previous_normals":smooth_normals,"surface":relative_surface,"basis":move.basis,
					"carrier":carrier,"gravity":force,"air":air,"gain":maxf(impact,swing[side]),
					"dt":h,"ratio":step_ratio,"remaining":passes-substep-1,
					"back":1 if sync_contact else passes-substep,"reset":reset,"stretch":stretch_loss,"bend":bend_loss})
				pos=prediction[0]
				previous=prediction[1]
			else:
				if strain_rates:
					for i in range(part.x,part.y):
						if inverse_mass[i]>0.:
							motion[i]=((pos[i]-previous[i])*step_ratio-carrier).limit_length(15.*h)
					Rates.relax(pos,motion,inverse_mass,side_edges,stretch_loss)
					Rates.flex(pos,motion,inverse_mass,hinges_by_side[side],bend_loss)
				for i in range(part.x,part.y):
					if strain_rates:
						if inverse_mass[i]==0.:
							pos[i]=target[i]-motion[i]*(passes-substep-1)
							continue
						var delta := motion[i]
						if not reset:
							var normal := (move.basis*smooth_normals[i]).normalized()
							# The descent A/B switch only removes the downward root speed.
							var relative := delta+carrier
							if not airflow and draft>0.: relative-=down*maxf(0.,carrier.dot(down))
							delta+=Rates.pressure(relative,normal)
						if (impact>0. or swing[side]>0.) and arm_weight[i]>.01:
							var plane:=arm_plane[i]-relative_surface[i]*(1 if sync_contact else passes-substep)
							var n:=arm_normal[i]
							var before:float=(pos[i]-plane).dot(n)
							var slip:=delta-relative_surface[i]
							var approach:float=-slip.dot(n)
							if approach>maxf(before,0.):
								var reaction:float=(approach-maxf(before,0.))*arm_weight[i]*maxf(impact,swing[side])
								var lateral:=slip.slide(n)
								delta+=n*reaction-lateral.limit_length(.38*reaction)
						previous[i]=pos[i]-carrier
						pos[i]+=delta+force
						continue
					if inverse_mass[i]==0.:
						pos[i]=target[i]
						continue
					var v := (pos[i]-previous[i])*step_ratio
					previous[i]=pos[i]
					pos[i]+=v.limit_length(15.*h)*damping+force
			for i in range(part.x,part.y):
				var probe := sample_inv*pos[i]
				skirt_width[i]=skirt.call(probe,side) if probe.y>.66 and probe.y<1.005 and absf(probe.z)<.31 else 0.
			if native_enabled:
				var limb_end:=PackedVector3Array([shoulder,elbow,wrist,hand])
				for j in range(4,end_limb.size()):
					limb_end.append(origin_limb[j].lerp(end_limb[j],float(substep+1)/passes))
				var result:Array=panels[side].solve(pos,previous,limb_end,
					arm_normal,arm_plane,sample_belt,skirt_width)
				pos=result[0]
				previous=result[1]
				continue
			for sweep in 8:
				if local_folds:
					local_edges(side_edges,folded_by_side[side],sweep%2==0)
				elif intrinsic:
					folded_edges(side_edges,folded_by_side[side],sweep%2==0)
				else:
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
				if sweep%2==0 or sweep==5:
					for i in range(part.x,part.y):
						if inverse_mass[i]==0.: continue
						contact(i,shoulder,elbow,wrist,hand,inv,belt,side,arm_bounds,forearm_bounds,hand_bounds,hang)
			for i in range(part.x,part.y):
				contact_normals[i]=Vector3.ZERO
			finish_arm_contact(part,shoulder,elbow,wrist)
			# Each material edge belongs to this pass once, including shared edges.
			for edge in side_edges:
				var a := int(edge.x)
				var b := int(edge.y)
				var low := pos[a].min(pos[b])
				var box := AABB(low,pos[a].max(pos[b])-low)
				if box.intersects(upper_edge_bounds): edge_contact(a,b,shoulder,elbow,.066)
				if box.intersects(lower_edge_bounds): edge_contact(a,b,elbow,wrist,.052)
			if side==0:
				for i in range(part.x,part.y):
					if contact_normals[i]==Vector3.ZERO:
						continue
					var guard := sample_belt.basis*Saya.push(sample_inv*pos[i])
					var correction := guard-inward_component(guard,contact_normals[i])
					pos[i]+=correction
					previous[i]+=correction
			if audit.is_valid() and side==0:
				var saved := pos.duplicate()
				var history := previous.duplicate()
				solve_patch(side,part)
				pos=saved
				previous=history
				audit.call("initial")
			if coupled:
				solve_patch(side,part)
				continue
			if intrinsic:
				limit_material_area(face_ranges[side])
			if audit.is_valid() and side==0: audit.call("area")
			limit_extension(extension_limits[side])
			if audit.is_valid() and side==0: audit.call("edge")
			if local_folds:
				# Contact projection cannot pay for itself by stretching
				# the rim. Keep displacement tangent to the contact where
				# the tangent plane intersects the material reach ball.
				for i in range(part.x,part.y):
					if inverse_mass[i]==0.: continue
					var sep := pos[i]-pos[anchors[i]]
					var radius := reach[i]
					if sep.length_squared()<=radius*radius: continue
					var normal := contact_normals[i]
					var depth := maxf(0.,sep.dot(normal))
					var projected := sep.limit_length(radius)
					if depth>0. and depth<radius:
						projected=normal*depth+sep.slide(normal).limit_length(sqrt(radius*radius-depth*depth))
					var change := projected-sep
					pos[i]+=change
					previous[i]+=change
	if sync_contact: prior_belt=belt
	if audit.is_valid(): audit.call("final")
	if probe: probe.transfer(world,pos,target,reset,velocity,rate)
	last_step=h
	normals(pos,smooth_normals)
	var columns := PackedVector3Array()
	if not fitted_bind.is_empty():
		for kernel in panels: columns.append_array(kernel.transfer(pos,fitted_bind))
		assert(columns.size()==3*rest.size())
		transfer_steps+=1
	for i in rest.size():
		var patch: Basis
		if not columns.is_empty() and columns[3*i].length_squared()>.5:
			patch=Basis(columns[3*i],columns[3*i+1],columns[3*i+2])
		else:
			patch=smooth_basis(pos,smooth_normals,i)*rest_smooth[i]
		var turn := patch if patch.determinant()>.5 else belt.basis
		frames[start+i]=Transform3D(turn,pos[i]-turn*(rest[i]+cut_offset[i] if cut_study else rest[i]))
	step_usec=Time.get_ticks_usec()-began

# Folded faces may occupy less area in space, but cannot gain material.
# Use the gradients of twice the triangle area, respecting fixed seams.
func limit_material_area(span: Vector2i) -> void:
	for i in range(span.x,span.y):
		var a := triangles[i*3]
		var b := triangles[i*3+1]
		var c := triangles[i*3+2]
		var ab := pos[b]-pos[a]
		var ac := pos[c]-pos[a]
		var n := ab.cross(ac)
		var limit := 2.*material_area[i]
		if n.length_squared()<=limit*limit: continue
		var area := n.length()
		n/=area
		var gb := ac.cross(n)
		var gc := n.cross(ab)
		var ga := -gb-gc
		var denom := ga.length_squared()*inverse_mass[a]+gb.length_squared()*inverse_mass[b]+gc.length_squared()*inverse_mass[c]
		if denom<1e-9: continue
		var amount := (area-limit)/denom
		for j in [a,b,c]:
			var correction: Vector3 = (ga if j==a else (gb if j==b else gc))*(amount*inverse_mass[j])
			pos[j]-=correction
			previous[j]-=correction

# Sub-grid folds store slack. A straight coarse chord can shorten to the
# dressed chord without forcing the whole pocket open. Only the spread
# triangle supplies the upper bound. Cross-fold bending remains dressed.
# In the denser study reuse the displacement for the actual projection.
# Keep the same sweep order, slack interval and zero-mass anchors.
func local_edges(edges: PackedVector3Array, folded: PackedFloat32Array, forward: bool) -> void:
	for j in edges.size():
		var i := j if forward else edges.size()-1-j
		var e := edges[i]
		var a := int(e.x)
		var b := int(e.y)
		var d := pos[b]-pos[a]
		var d2 := d.length_squared()
		var bound := e.z
		if d2<=bound*bound:
			bound=folded[i]
			if d2>=bound*bound: continue
		var mobility := inverse_mass[a]+inverse_mass[b]
		if mobility==0. or d2<.00000001: continue
		var push := d*((1.-bound/d.length())/mobility)
		pos[a]+=push*inverse_mass[a]
		pos[b]-=push*inverse_mass[b]

func folded_edges(edges: PackedVector3Array, folded: PackedFloat32Array, forward: bool) -> void:
	for j in edges.size():
		var i := j if forward else edges.size()-1-j
		var link := edges[i]
		var d2 := pos[int(link.x)].distance_squared_to(pos[int(link.y)])
		if d2>link.z*link.z:
			constrain(link,1.)
		elif d2<folded[i]*folded[i]:
			link.z=folded[i]
			constrain(link,1.)

func fit_opening(nodes: PackedInt32Array, axis: Vector3) -> void:
	# The cuff retains its authored oblique shape where there is enough
	# cloth. It can slide along the forearm without steering the pocket.
	var lower := -.044
	var upper := .014
	for i in nodes:
		for path in opening_paths[i]:
			var delta := target[i]-target[int(path.x)]
			var axial := delta.dot(axis)
			var radius := sqrt(maxf(0.,path.y*path.y-delta.slide(axis).length_squared()))
			lower=maxf(lower,-axial-radius)
			upper=minf(upper,-axial+radius)
	var slide := clampf(0.,lower,upper) if lower<=upper else clampf(upper,-.044,.014)
	for i in nodes:
		var fitted := target[i]+axis*slide
		# A deep bend can exhaust the available material even after sliding.
		# Let the rim give locally instead of pulling the sewn edge apart.
		for attempt in 2:
			for path in opening_paths[i]:
				var origin := target[int(path.x)]
				fitted=origin+(fitted-origin).limit_length(path.y)
		target[i]=fitted
		pos[i]=fitted
		previous[i]=fitted

func set_rest_contacts(shoulders: Array[Vector3]) -> void:
	upper_contact.resize(rest.size())
	rest_arm_radius.resize(rest.size())
	crown_contact.resize(rest.size())
	crown_flex.resize(rest.size())
	if upper_drape: worn=rest.duplicate()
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
			if upper_flex and pin_sites[i]<0 and cuff_sites[i]==0 and inverse_mass[i]>0.:
				var height := rest[i].y
				crown_flex[i]=smoothstep(1.07,1.15,height)*(1.-smoothstep(1.30,1.41,height))
				crown_flex[i]*=1.-smoothstep(.12,.19,radial.length())
			if arm_fit or upper_fit or upper_drape:
				var near_end := shoulders[side] if upper_contact[i] else elbow
				var far_end := elbow if upper_contact[i] else wrist
				var axis: Vector3 = far_end-near_end
				var along := clampf((rest_contact_center[i]-near_end).dot(axis)/axis.length_squared(),0.,1.)
				var taper: Vector2 = ARM_TAPER[0 if upper_contact[i] else 1]
				rest_arm_radius[i]=lerpf(taper.x,taper.y,along)
				if (upper_fit or upper_drape) and upper_contact[i] and pin_sites[i]<0 and cuff_sites[i]==0:
					var lateral := radial.x*(1. if side==0 else -1.)
					var radius:=radial.length()
					# Keep the sewn shoulder and full cuff profile. Only the
					# exterior upper arm is inside this resting contact band.
					var axial_room := smoothstep(.10,.27,along)*(1.-smoothstep(.88,1.,along))
					var outer := smoothstep(.012,.034,lateral)*(1.-smoothstep(.070,.104,radius))
					crown_contact[i]=axial_room*outer
					if upper_drape:
						var desired := maxf(rest_arm_radius[i]+.005,radius*.72)
						worn[i]-=radial.normalized()*maxf(0.,radius-desired)*crown_contact[i]

func limit_extension(links: PackedVector3Array) -> void:
	for sweep in 6:
		var changed := false
		for index in links.size():
			var link := links[index if sweep%2==0 else links.size()-index-1]
			if pos[int(link.x)].distance_squared_to(pos[int(link.y)])>link.z*link.z:
				limit_contact_link(link)
				changed=true
		if not changed:
			break

func limit_contact_link(link: Vector3) -> void:
	var a := int(link.x)
	var b := int(link.y)
	if contact_normals[a]==Vector3.ZERO and contact_normals[b]==Vector3.ZERO:
		constrain(link,1.,.57)
		return
	var delta := pos[b]-pos[a]
	var length := delta.length()
	var direction := delta/length
	# Keep most of each length correction tangent to the active contact.
	var first := direction-inward_component(direction,contact_normals[a])
	var second := -direction-inward_component(-direction,contact_normals[b])
	var mobility := direction.dot(first)*inverse_mass[a]-direction.dot(second)*inverse_mass[b]
	if mobility<.0001:
		return
	var amount := (length-link.z)/maxf(mobility,.70)
	var u := first*amount*inverse_mass[a]
	var v := second*amount*inverse_mass[b]
	pos[a]+=u
	pos[b]+=v
	previous[a]+=u*.57
	previous[b]+=v*.57

func inward_component(direction: Vector3, normal: Vector3) -> Vector3:
	return normal*minf(0.,direction.dot(normal))*.86

func edge_contact(a: int, b: int, start_point: Vector3, end_point: Vector3, radius: float) -> void:
	var pair := Geometry3D.get_closest_points_between_segments(pos[a],pos[b],start_point,end_point)
	var normal := pair[0]-pair[1]
	var distance := normal.length()
	if distance>=radius or distance<.0001:
		return
	var along := pos[b]-pos[a]
	var t := clampf((pair[0]-pos[a]).dot(along)/maxf(along.length_squared(),.00000001),0.,1.)
	var w0 := (1.-t)*inverse_mass[a]
	var w1 := t*inverse_mass[b]
	var mobility := w0*(1.-t)+w1*t
	if mobility<.001:
		return
	normal/=distance
	var cap := .010/maxf(1.,maxf(w0,w1)) if local_folds else .010
	var displacement := normal*minf(cap,(radius-distance)*.52/mobility)
	var u := displacement*w0
	var v := displacement*w1
	pos[a]+=u
	pos[b]+=v
	previous[a]+=u
	previous[b]+=v
	if w0>.03: contact_normals[a]=normal
	if w1>.03: contact_normals[b]=normal

func finish_arm_contact(part: Vector2i, shoulder: Vector3, elbow: Vector3, wrist: Vector3) -> void:
	for i in range(part.x,part.y):
		if arm_weight[i]<.60 or inverse_mass[i]==0.: continue
		var near := Geometry3D.get_closest_point_to_segment(pos[i],shoulder,elbow)
		var far := Geometry3D.get_closest_point_to_segment(pos[i],elbow,wrist)
		var upper := near.distance_squared_to(pos[i])<far.distance_squared_to(pos[i])
		var center := near if upper else far
		var radial := pos[i]-center
		var minimum := .074 if upper else .059
		var amount := clampf(minimum-radial.dot(arm_normal[i]),0.,.021)
		var push := arm_normal[i]*amount
		pos[i]+=push
		previous[i]+=push
		if amount>.001:
			contact_normals[i]=arm_normal[i]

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
		inv: Transform3D, belt: Transform3D, side: int, arm_bounds: AABB, forearm_bounds: AABB, hand_bounds: AABB, hang: float) -> void:
	var p := pos[i]
	if not opening_boundary:
		if hang_gain[i]>0.:
			# Allow the hanging return to rise in descent and settle below
			# the opening as the draft fades.
			var allowed := wrist+stable_down*(hang_depth[i]*hang-.031)
			var over := (allowed-p).dot(stable_down)
			p+=stable_down*clampf(over*.42,0.,.045)*hang_gain[i]
		if cuff_sites[i]:
			# The sewn cuff opening may slide and rotate. This bound is soft and
			# only acts when the living forearm is pulling away from the opening.
			var over := p-target[i]
			p+=(over.limit_length(.023)-over)*.41
	if arm_weight[i]>.0:
		p+=arm_normal[i]*maxf(0.,(arm_plane[i]-p).dot(arm_normal[i]))*arm_weight[i]*.80
		if not opening_boundary and not source_joints[i].is_empty():
			var separation := p-arm_target[i]
			var reach := .018+.075*(1.-arm_weight[i])
			p+=(separation.limit_length(reach)-separation)*arm_weight[i]*.54
	if arm_bounds.has_point(p): p=outside(p,shoulder,elbow,.060)
	if forearm_bounds.has_point(p): p=outside(p,elbow,wrist,.047)
	if hand_bounds.has_point(p): p=outside(p,wrist,hand,.044)
	var local := inv*p
	if local.y>.58 and local.y<1.42:
		# Reject a clear point before the skirt ellipse and segmented
		# scabbard. Use the existing saya broad phase, not a smaller hull.
		if local_folds and p==pos[i]:
			var outside_body := local.x*(1. if side==0 else -1.)>maxf(.160,skirt_width[i]*.91)
			if outside_body and (side==1 or local.x>.38 or local.y<.70 or local.y>1.24 or local.z>.43 or local.z<-.78):
				return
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

func capsule_bounds(a: Vector3, b: Vector3, radius: float) -> AABB:
	var origin := a.min(b)
	return AABB(origin,a.max(b)-origin).grow(radius)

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

# Work on the same contact manifold for one substep. Recheck reach and
# neighbours together rather than snapping a single point to a distant
# intersection of a sphere and a nearly parallel contact plane.
func solve_patch(side: int, part: Vector2i) -> void:
	var links := extension_limits[side]
	for i in range(part.x,part.y):
		plane_offset[i]=pos[i].dot(contact_normals[i])
	for sweep in 8:
		if sweep==0 or sweep==3:
			limit_material_area(face_ranges[side])
		for i in range(part.x,part.y):
			if inverse_mass[i]==0.: continue
			var n := contact_normals[i]
			var gap := plane_offset[i]-n.dot(pos[i])
			var step := n*maxf(0.,gap)*.53
			var arm := pos[i]+step-pos[anchors[i]]
			if arm.length_squared()>reach[i]*reach[i]:
				step+=(arm.limit_length(reach[i])-arm)*.87
			pos[i]+=step
			previous[i]+=step
		for index in links.size():
			var e := links[index if sweep%2==0 else links.size()-1-index]
			var a := int(e.x)
			var b := int(e.y)
			var d := pos[b]-pos[a]
			if d.length_squared()<=e.z*e.z: continue
			var total := inverse_mass[a]+inverse_mass[b]
			if total<=0.: continue
			var push := d*((1.-e.z/d.length())/total)
			var u := push*inverse_mass[a]
			var v := push*inverse_mass[b]
			pos[a]+=u
			pos[b]-=v
			previous[a]+=u*.78
			previous[b]-=v*.78
		if audit.is_valid(): audit.call("joint%d"%sweep)
