extends Skeleton3D
const Aoi = preload("res://avatar/aoi.gd")
# Body skinned only on the fitted side of the sewing line. Each hanging
# pocket is a separate single-layer grid, shared by the two rendered faces.
const W := 6
const H := 8
const COUNT := W*H
const FIT := 80
var mesh := MeshInstance3D.new()
var skins: Array[ArrayMesh] = []
var support := PackedFloat32Array()
var pocket_release := PackedFloat32Array()
var rest := PackedVector3Array()
var pos := PackedVector3Array()
var last := PackedVector3Array()
var links := PackedVector4Array()
var woven_sleeve := false
var shaped_sleeve := false
var material_study := false
const SleeveSurface = preload("res://avatar/sleeve_surface.gd")
var continuous: SleeveSurface
var seam_study := false
var strain_edges := PackedVector3Array()
var patch_bind_inverse: Array[Basis] = []
var span_bind_inverse: Array[Basis] = []
var cloth_cells: Array[Vector4i]
var rest_areas := PackedFloat32Array()
var sewn_reach := PackedFloat32Array()
var fold_lines: Array[Vector3i]
var fold_centers := PackedFloat32Array()
var frames: Array[Transform3D] = []
var prev := Transform3D.IDENTITY
var old_h := 0.
var contact := true
var bind_ids := PackedInt32Array()

const Profiles = preload("res://avatar/cloth/profile.gd")
var pocket: Dictionary
var bag: Dictionary
var inertial := false
var underarm_drape := false
var hanging_sleeve := false
var free_sleeve := false
var inverse_mass := PackedFloat32Array()
var bag_stretch := 1.
var drape_weights: PackedFloat32Array
var bag_rest: PackedVector3Array
var bag_release := PackedFloat32Array()
const Wrap = preload("res://avatar/wrap.gd")
const Tube = preload("res://avatar/tube.gd")
var garment: Wrap

# Inside face of the kosode. Two sewn boundaries, a sliding arm support,
# free bottom selvage. World gravity is evaluated in skeleton space.
const Shell=preload("res://avatar/sode.gd")
var shell: Shell
const Cuff = preload("res://avatar/cuff.gd")
var cuff_ring: Cuff
const GUSSET := 337
const SUPPORT := [23,24,41,4,5,22]
const C := 9
const ROWS := 5
const PANEL := C*ROWS
var net := PackedVector3Array()
var memory := PackedVector3Array()
var rail := PackedVector3Array()
var contact_line := PackedVector3Array()
var dt_last:=0.

func underarm(p:Vector3) -> Vector3:
	var x:=absf(p.x)
	var ax:=.15+.235*(1.413-p.y)+.165*maxf(1.19-p.y,0.)
	if p.x>0.: ax-=.010
	var v:=clampf((ax+.031-x)/.10,0.,1.)
	var rim:=smoothstep(.219,.26,x)*(1.-smoothstep(.994,1.08,p.y))
	var free:=(1.-rim)*smoothstep(.18,.96,v)*smoothstep(.125,.158,x)*smoothstep(.795,.977,p.y)*(1.-smoothstep(1.355,1.398,p.y))
	return Vector3(clampf((1.345-p.y)/.415,0.,1.)*(C-1),v*(ROWS-1),free)

func make_bag():
	for side in 2:
		for c in C:
			rail.append(bag_rest[side*PANEL+c])
	net.resize(PANEL*2)
	memory.resize(net.size())
	contact_line.resize(rail.size())

func sewn(index: int, width: int, panel: int) -> bool:
	var column := index%panel
	if hanging_sleeve and width==W:
		return column==0
	return column<width and (not inertial or column==0 or column==width-1)

func limit(a:int,b:int,length:float,ratio:float) -> void:
	var d:=net[b]-net[a]
	var magnitude:=d.length()
	if magnitude<=length: return
	var excess:=d*((magnitude-length)*minf(1.,ratio*bag_stretch)/magnitude)
	if sewn(a,C,PANEL):
		if not inertial or not sewn(b,C,PANEL): net[b]-=excess
	elif inertial and sewn(b,C,PANEL): net[a]+=excess
	else:
		net[a]+=excess*.5
		net[b]-=excess*.5

func hang(dt:float,down:Vector3,reset:bool,move:Transform3D,draft:float,frame_lift:float) -> void:
	var steps:=clampi(ceili(dt*90.),1,9)
	var h:=clampf(dt/steps,.001,.012)
	var inv:=frames[0].affine_inverse()
	var wind_gain: float = bag.wind_gain/bag.mass_ratio
	var damping: float = bag.damping_per_s
	var inertia: float = bag.inertia_gain
	var arm_radius: float = bag.arm_radius_m
	var old_line := contact_line.duplicate() if inertial else PackedVector3Array()
	for side in 2:
		var first:=side*PANEL
		var sign_x:=1. if side==0 else -1.
		var upper:=frames[23 if side==0 else 4]
		var lower:=frames[24 if side==0 else 5]
		var shoulder:=upper*rail[side*C]
		var elbow:=upper*rail[side*C+3]
		var cuff:=lower*rail[side*C+C-1]
		var span:=absf(cuff.x-shoulder.x)
		var open:=smoothstep(.138,.405,span)
		var along_arm:=(cuff-shoulder).normalized()
		var inward:=Vector3.LEFT*sign_x
		var start:=side*C
		for c in C:
			var u:=float(c)/(C-1)
			var point:=rail[start+c]
			contact_line[start+c]=(upper*point).lerp(lower*point,smoothstep(.25,.52,u))
			var crown:=side*Shell.COUNT+c*Shell.H+Shell.MID
			contact_line[start+c]+=(shell.x[crown]-shell.guide[crown])*open*shell.load_ratio[side]
			if reset:
				for row in ROWS:
					var i:=first+row*C+c
					var delta := bag_rest[i]-bag_rest[first+c]
					net[i]=contact_line[start+c]-down*delta.y+upper.basis*Vector3(delta.x,0.,delta.z)
					memory[i]=net[i]
		if not reset:
			if inertial:
				for i in range(first,first+PANEL):
					net[i]=move*net[i]
					memory[i]=move*memory[i]
				for i in range(start,start+C): old_line[i]=move*old_line[i]
			else:
				for i in range(first+C,first+PANEL):
					var travel:=((move*net[i]-net[i])*(.18*inertia)).limit_length(.03)
					net[i]+=travel
					memory[i]+=travel
		# Capsule projection on the entire wrist sheet as well as
		# the underarm sheet. Pinned rows retain seam support.
		for i in range(side*COUNT+W,(side+1)*COUNT):
			var a:=Geometry3D.get_closest_point_to_segment(pos[i],shoulder,elbow)
			var b:=Geometry3D.get_closest_point_to_segment(pos[i],elbow,cuff)
			var near:=a if a.distance_squared_to(pos[i])<b.distance_squared_to(pos[i]) else b
			var gap:=pos[i]-near
			if gap.length()<.059:
				var push:=gap.normalized()*(.059-gap.length())*open
				pos[i]+=push
				last[i]+=push*.84
		for tick in steps:
			for i in range(first,first+PANEL):
				var rail_index := start+(i-first)%C
				if sewn(i,C,PANEL):
					net[i]=old_line[rail_index].lerp(contact_line[rail_index],float(tick+1)/steps) if inertial and not reset else contact_line[rail_index]
					continue
				var dv:=(net[i]-memory[i])*(h/maxf(h*.25,dt_last))
				memory[i]=net[i]
				var follow := 1. - bag_release[i]
				# Compression against the flank damps the sheet as
				# the hand comes back down, before it can invert.
				if not inertial and open<.5:
					var row:=(i-first)/C
					var tucked:=net[first+i%C]+down*.083*row
					dv+=(tucked-net[i])*185.*(.5-open)*follow*h*h
				var force := down*9.81
				if draft>.002:
					var row := (i-first)/C
					var slack := smoothstep(.11,1.,float(row)/(ROWS-1))
					var column := (i-first)%C
					var rise := .100*row-(net[i]-contact_line[start+column]).dot(down)
					var vent := 1.-smoothstep(.045,.125,rise)
					var speed := clampf(draft+dv.dot(down)/h*.60,0.,6.8)
					force += ((.76*speed*speed*vent+frame_lift)*-down-inward*.42*speed*speed)*(slack*wind_gain)
				var rate := damping if inertial else damping+13.*(1.-open)*follow
				net[i]+=dv.limit_length(4.*h)*exp(-rate*h)+force*h*h
			for repeat in 4:
				if inertial:
					for c in range(1,C):
						var i := first+c
						limit(i-1,i,bag_rest[i-1].distance_to(bag_rest[i])+.003,.94)
				for r in range(1,ROWS):
					for c in C:
						var u:=float(c)/(C-1)
						var i:=first+r*C+c
						var drop:=.403+.007*smoothstep(0.,.77,u)
						limit(i-C,i,drop/(ROWS-1),.95)
						if c: limit(i-1,i,.068,.88)
						if c>1: limit(i-2,i,.121,.34)
						if c: limit(i-C-1,i,.127,.43)
						if c+1<C: limit(i-C+1,i,.127,.43)
						if r>1: limit(i-2*C,i,drop*.495,.40)
						if c==0:
							# Short armhole seam, not a clamped lower edge.
							limit(first,i,.38*r/(ROWS-1),.5)
							net[i]=net[i].lerp(net[first]+down*.38*r/(ROWS-1),.055)
						if c==C-1:
							# Share edge tension with the hanging wrist pocket.
							# The opening itself remains supported by the lip.
							var edge:=side*COUNT+roundi(float(r)*(H-1)/(ROWS-1))*W
							var join:=pos[edge]-net[i]
							var excess:=join-join.limit_length(.036)
							var pull:=excess.limit_length(.02)*open
							net[i]+=pull*.35
							if woven_sleeve:
								memory[i]+=pull*.315
							pos[edge]-=pull*.13
							last[edge]-=pull*.116
						var before_contact := net[i]
						var joint:=Geometry3D.get_closest_point_to_segment(net[i],shoulder,elbow)
						var other:=Geometry3D.get_closest_point_to_segment(net[i],elbow,cuff)
						if net[i].distance_squared_to(other)<net[i].distance_squared_to(joint): joint=other
						var delta:=net[i]-joint
						if delta.length()<arm_radius: net[i]=joint+delta.normalized()*arm_radius
						var local:=inv*net[i]
						local.x=sign_x*maxf(.167,local.x*sign_x)
						if side == 0:
							var offset := Aoi.push(local)
							local += offset
							if not woven_sleeve:
								memory[i]+=frames[0].basis*offset*.8
						net[i]=frames[0]*local
						if woven_sleeve:
							# Projecting a trapped fold is a positional correction.
							# Avoid injecting the displacement as a new velocity.
							memory[i]+=(net[i]-before_contact)*.86
				if inertial:
					for i in range(first,first+PANEL):
						if not sewn(i,C,PANEL):
							var correction := arm_contact(net[i],shoulder,elbow,cuff,arm_radius)
							net[i]+=correction
							memory[i]+=correction*.86
		# Transfer three transverse samples of the shared sheet per
		# column. Duplicate the source frames to preserve exact bind
		# detail when the cloth compresses against the torso.
		for c in C:
			var u:=float(c)/(C-1)
			var point:=rail[start+c]
			var fitted:=upper.interpolate_with(lower,smoothstep(.25,.52,u))
			for band in 3:
				var v:=float(band+1)/3.
				var r:=v*(ROWS-1)
				var i:=first+c+mini(int(r),ROWS-2)*C
				var blend := r-mini(int(r),ROWS-2)
				var q:=net[i].lerp(net[i+C],blend)
				var release := lerpf(bag_release[i],bag_release[i+C],blend)
				if woven_sleeve and c>0 and c<C-1:
					var neighbors := (net[i-1]+net[i+1]).lerp(net[i+C-1]+net[i+C+1],blend)*.5
					# Filter only the short ripples between adjacent proxy
					# columns. Keep the two sewn edges and general drape.
					q+= (neighbors-q).limit_length(.045)*(.55*v)
				var along_offset := .042 if woven_sleeve else .085
				q+=along_arm*along_offset*v*smoothstep(.22,.86,u)*open
				var fold_blend := 0.
				var drape_pitch := 0.
				var drape_drop := Vector3.ZERO
				var cross_axis := frames[0].basis.x
				if underarm_drape:
					# Expose the free sheet between the sewn edges. Fade the
					# extra transfer where the sheet runs close to arm or flank.
					var waist := inv*q
					var flank := .167*(1.-smoothstep(.075,.24,absf(waist.z)))
					var upper_gap := q.distance_to(Geometry3D.get_closest_point_to_segment(q,shoulder,elbow))
					var lower_gap := q.distance_to(Geometry3D.get_closest_point_to_segment(q,elbow,cuff))
					fold_blend=smoothstep(.06,.26,u)*(1.-smoothstep(.59,.94,u))*smoothstep(.12,.78,v)
					fold_blend*=1.-smoothstep(.23,.40,span)
					fold_blend*=smoothstep(.008,.065,sign_x*waist.x-flank)*smoothstep(.942,1.103,point.y)
					fold_blend*=smoothstep(arm_radius-.002,arm_radius+.034,minf(upper_gap,lower_gap))
					var hanging := q-net[first+c]
					var fitted_down := (fitted.basis*Vector3.DOWN).slide(cross_axis)
					var drape_down := hanging.slide(cross_axis)
					if not drape_down.is_zero_approx() and not fitted_down.is_zero_approx():
						drape_pitch=clampf(fitted_down.signed_angle_to(drape_down,cross_axis),-.38,.38)*fold_blend
					drape_drop=down*(clampf(hanging.dot(down)*.15,0.,.025)*fold_blend)
				var delta:=(q-fitted*(point+inward*(.10*v-.031))).limit_length(.387)
				for channel in 3:
					var index:=side*3+channel
					var anchor:=frames[SUPPORT[index]]
					# The free section cannot pass through the arm to
					# the outside face when the elbow flexes.
					var local:=anchor.basis.inverse()*delta
					var lag_z := clampf(local.z,-.032,.032) - clampf(local.z,-.005,.005)
					local.z=clampf(local.z,-.005,.005)
					local.x=-sign_x*maxf(-sign_x*local.x,.20*delta.length())
					var offset:=anchor.basis*local*open
					if inertial:
						var sagittal := (q-fitted*(point+inward*(.10*v-.031))).dot(anchor.basis.z)
						var carry := clampf(sagittal,-.085,.085)
						if fold_blend>0.:
							# A soft bound preserves motion within the fold even
							# when the old fixed offset would have saturated.
							carry=lerpf(carry,.135*tanh(sagittal/.14),fold_blend)
						offset+=anchor.basis.z*(carry-local.z*open)
					else:
						offset+=anchor.basis.z*lag_z*release
					var ease:=shell.load_ratio[side]*v*smoothstep(.0,.27,u)*(1.-smoothstep(.46,.82,u))
					offset+=down*.077*ease*open+inward*.091*ease*open*open*open
					# Let the facing turn with the crease while slack is
					# released. Keep the top edge and mouth flat.
					var slack:=smoothstep(.24,.40,span)*v
					if woven_sleeve:
						# Larger folds come from the cloth sheet. Reduce the
						# alternating ridges that were sculpted over it.
						slack*=.28
					var pleat:float=[0.,-.18,.16,-.28,.08,.24,-.23,.18,0.][c]
					var ridge:float=[0.,.003,.015,-.008,-.006,.011,.004,-.017,0.][c]
					var ref:=point+inward*(.10*v-.031)
					var center:=anchor*ref
					anchor.basis=anchor.basis*Basis(Vector3.RIGHT,pleat*slack*2.1)
					if fold_blend>0.:
						anchor.basis=Basis(cross_axis,drape_pitch)*anchor.basis
						offset+=drape_drop
					anchor.origin=center+offset+anchor.basis.z*ridge*slack*1.25-anchor.basis*ref
					frames[GUSSET+(index*3+band)*C+c]=anchor
	dt_last=h

var extra_bind_start := 0
var native_bag := false
var stitched_lip_start := 0
var body_bind_count := FIT

func init(full := false, skin_binds := FIT, profile: Profiles = null) -> void:
	var source: Profiles = profile if profile else Profiles.standard()
	inertial = full and source.inertial_sleeve
	woven_sleeve = full and free_sleeve and source.woven_sleeve
	shaped_sleeve = woven_sleeve and source.shaped_sleeve
	if shaped_sleeve and OS.is_debug_build():
		var args := OS.get_cmdline_user_args()
		seam_study = args.has("--sleeve-seam-study")
		material_study = seam_study or args.has("--sleeve-material-study")
	var region: Dictionary = source.regions.sleeve_pockets
	rest = region.rest
	if inertial:
		for i in rest.size():
			var depth := float((i%COUNT)/W)/(H-1)
			# Folded layers give the lower edge more mass than the single
			# layer beside the cuff. Fixed seams have no inverse mass.
			inverse_mass.append(0. if sewn(i,W,COUNT) else lerpf(1.,.43,smoothstep(.10,1.,depth)))
	if woven_sleeve:
		sewn_reach.resize(rest.size())
		for side in 2:
			var first := side*COUNT
			for row in H:
				for column in W:
					var i := first+row*W+column
					if i==first:
						continue
					var path := INF
					if column>0:
						path=sewn_reach[i-1]+rest[i].distance_to(rest[i-1])
					if row>0:
						path=minf(path,sewn_reach[i-W]+rest[i].distance_to(rest[i-W]))
					if column>0 and row>0:
						path=minf(path,sewn_reach[i-W-1]+rest[i].distance_to(rest[i-W-1]))
					sewn_reach[i]=path
					if row>0 and column>0 and column<W-1:
						fold_line(i-1,i,i+1)
					if row>0 and row<H-1:
						fold_line(i-W,i,i+W)
			for row in range(1,H-1):
				for column in W-1:
					var a := side*COUNT+row*W+column
					var cell := Vector4i(a,a+1,a+W,a+W+1)
					cloth_cells.append(cell)
					rest_areas.append((rest[cell.w]-rest[cell.x]).cross(rest[cell.z]-rest[cell.y]).length())
	support = region.support
	drape_weights = region.drape
	pocket = region.material
	for mobility: float in region.free:
		pocket_release.append(mobility*pocket.swing_release)
	var underarm_region: Dictionary = source.regions.sleeve_underarm
	bag = underarm_region.material
	bag_stretch = bag.stretch_gain
	bag_rest = underarm_region.rest
	for mobility: float in underarm_region.free:
		bag_release.append(mobility*bag.swing_release)
	body_bind_count = skin_binds
	if full:
		garment=Wrap.new(source)
		cuff_ring=Cuff.new(source)
		shell=Shell.new(source)
		make_bag()
	var size := FIT+COUNT*2+(Wrap.COUNT+SUPPORT.size()*3*C+Cuff.N*2+4*Cuff.BANDS+Shell.EXTRA if full else 0)
	extra_bind_start = size
	size += body_bind_count-FIT
	if woven_sleeve:
		stitched_lip_start=size
		size+=2
	var allow_study := native_bag or not OS.get_cmdline_user_args().has("--bag-trial")
	if native_bag and FileAccess.file_exists("res://panel/bag.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://panel/bag.json"))
		if data is Dictionary and data.get("version")==1:
			continuous=SleeveSurface.new(data,size,true,true)
			size+=continuous.rest.size()
	elif allow_study and shaped_sleeve and OS.is_debug_build() and OS.get_cmdline_user_args().has("--continuous-sleeve-study"):
		var study = JSON.parse_string(FileAccess.get_file_as_string(SleeveSurface.Source))
		if study is Dictionary and study.get("version")==1:
			if OS.get_cmdline_user_args().has("--sleeve-cut-study"):
				var path := "res://art/cloth/spread-cut.json"
				var cut = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
				if cut is Array and cut.size()==2:
					if OS.get_cmdline_user_args().has("--intrinsic-study"):
						var metric = JSON.parse_string(FileAccess.get_file_as_string("res://art/cloth/intrinsic.json"))
						if metric is Array and metric.size()==2:
							for side in 2:
								cut[side].metric=metric[side]
						else:
							push_error("Missing spread metric for debug cut")
					for side in 2:
						study.panels[side].cut=cut[side]
				else:
					push_error("Missing Blender cut study. Use the project checkout for this debug option.")
			if OS.get_cmdline_user_args().has("--local-folds") and study.panels[0].has("cut") and study.panels[0].cut.has("metric"):
				var pocket := OS.get_cmdline_user_args().has("--pocket-sleeves")
				var rings := pocket or OS.get_cmdline_user_args().has("--ring-sleeves")
				var file := "rings.json" if rings else "local-folds.json"
				if pocket:
					file="pocket.json"
					if "--cuff-fit-outline" in OS.get_cmdline_user_args():
						file="pocket-cuff-outline.json"
					elif "--cuff-fit-crown" in OS.get_cmdline_user_args():
						file="pocket-cuff-crown.json"
					elif "--cuff-fit-tailored" in OS.get_cmdline_user_args():
						file="pocket-cuff-tailored.json"
					elif "--cuff-fit-light" in OS.get_cmdline_user_args():
						file="pocket-cuff-light.json"
					elif "--cuff-fit-mild" in OS.get_cmdline_user_args():
						file="pocket-cuff-mild.json"
					elif "--cuff-fit-strong" in OS.get_cmdline_user_args():
						file="pocket-cuff-strong.json"
				var local = JSON.parse_string(FileAccess.get_file_as_string("res://art/cloth/"+file))
				if local is Dictionary and local.get("version")==1:
					for side in 2:
						var panel: Dictionary = local.panels[side]
						if not rings: panel.cut.crown=study.panels[side].cut.crown
					for lod in ["near","far"]:
						local.panels[0].cut[lod]=study.panels[0].cut[lod]
					study=local
				else:
					push_error("Missing local fold comparison")
			continuous=SleeveSurface.new(study,size,OS.get_cmdline_user_args().has("--sleeve-opening-study") or study.panels[0].has("cut"))
			size+=continuous.rest.size()
		else:
			push_error("Continuous sleeve study is missing its versioned surface asset")
	for i in size:
		add_bone("Cloth%d"%i)
	frames.resize(size)
	for edge: Vector3 in region.links:
		var a := int(edge.x)
		var b := int(edge.y)
		link(a,b,edge.z)
		if shaped_sleeve:
			register_material_span(a,b)
	if shaped_sleeve:
		for i in rest.size():
			patch_bind_inverse.append(patch_basis(rest,i,1).transposed())
			span_bind_inverse.append(patch_basis(rest,i,2).transposed())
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
	if free_sleeve and free>0.:
		# Release the return between the sewn edge and the loose pocket.
		# Keep the fitted wrist opening in its own anatomical region.
		var relative: Vector3 = p-Cuff.WRIST[side]
		var axis: Vector3 = (Cuff.ELBOW[side]-Cuff.WRIST[side]).normalized()
		var axial := absf(relative.dot(axis))
		var radius := relative.slide(axis).length()
		var mouth := (1.-smoothstep(.036,.101,axial))*(1.-smoothstep(.074,.117,radius))
		var released := smoothstep(.03,.100,depth)*smoothstep(.138,.198,absf(p.x))*(1.-mouth)
		free=maxf(free,released)
	return Vector4(u*(W-1),v*(H-1),free,side*COUNT)

func split(part: MeshInstance3D) -> ArrayMesh:
	var a := part.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[0]
	var j: PackedInt32Array = a[10].duplicate()
	var w: PackedFloat32Array = a[11].duplicate()
	# Keep numerical garment/proxy IDs intact. New body bind slots are
	# appended after the entire existing garment lattice.
	if body_bind_count>FIT:
		for k in j.size():
			if j[k]>=FIT:
				j[k] += extra_bind_start-FIT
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
				if use[a[10][k]] and w[k]>.0: flags[i]=1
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
		if garment: cols[-1].a=1. if flags[i]==1 and absf(p[i].x)>.166 else 0.
		norm.append(normal[i])
		if continuous and p.size()==58832:
			continuous.remember_native_skin(verts.size()-1,j.slice(8*i,8*i+8),w.slice(8*i,8*i+8))
		var uv := coordinate(p[i]) if flags[i]==1 else Vector4.ZERO
		if shaped_sleeve and flags[i]==1:
			var shaped := rounded_hem(p[i],uv.z)
			if not shaped.is_equal_approx(p[i]):
				verts[-1]=shaped
				norm[-1]=hem_normal(p[i],shaped,normal[i])
		if garment and flags[i]==1:
			var bag:=underarm(p[i])
			var loose:=bag.z
			if loose>0.:
				# The proxy samples are shared by both LODs. Preserve the
				# original bind transforms when gravity has no lever arm.
				var ids:=j.slice(8*i,8*i+8)
				var ws:=w.slice(8*i,8*i+8)
				for slot in 8:
					var g:=SUPPORT.find(ids[slot])
					if g<0 or ws[slot]<=0.: continue
					var x:=mini(C-2,int(bag.x))
					var y:=maxf(0.,bag.y*.75-1.)
					var r:=mini(1,int(y))
					var n:=GUSSET+(g*3+r)*C+x
					var weight:=ws[slot]*loose
					var f:=bag.x-x
					var t:=y-r
					ids.append_array(PackedInt32Array([n,n+1,n+C,n+C+1]))
					ws.append_array(PackedFloat32Array([weight*(1.-f)*(1.-t),weight*f*(1.-t),weight*(1.-f)*t,weight*f*t]))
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
			cuff_ring.bind_vertex(p[i],j,w,8*i)
			if uv.z<=0.: shell.bind_section(p[i],j,w,8*i)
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
		if seam_study and not panel:
			# Keep the assigned fitted/cloth fraction on both sides of the
			# seam instead of letting the eight-weight cap change that ratio.
			var nodes := PackedInt32Array([n,n+1,n+stride,n+stride+1])
			var bary := PackedFloat32Array([(1.-x)*(1.-y),x*(1.-y),(1.-x)*y,x*y])
			append_seam_study_weights(j.slice(k,k+8),w.slice(k,k+8),nodes,bary,uv.z,bones,weights)
			continue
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
	if woven_sleeve:
		for vertex in verts.size():
			bind_stitched_lip(verts[vertex],bones,weights,vertex*8)
	if continuous:
		continuous.bind_mesh(p.size()==58832,bones,weights,verts)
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
	if garment:
		var fabric:=ShaderMaterial.new()
		fabric.shader=preload("res://silk.gdshader")
		if woven_sleeve:
			fabric.set_shader_parameter("fold_lighting",.40)
		silk.surface_set_material(0,fabric)
	skins.append(silk)
	return model

func append_seam_study_weights(fitted_ids: PackedInt32Array, fitted_weights: PackedFloat32Array,
		nodes: PackedInt32Array, bary: PackedFloat32Array, share: float, bones: PackedInt32Array,
		weights: PackedFloat32Array) -> void:
	var total := 0.
	for slot in 4:
		var largest := 0
		for candidate in range(1,fitted_weights.size()):
			if fitted_weights[candidate]>fitted_weights[largest]: largest=candidate
		bones.append(fitted_ids[largest])
		weights.append(fitted_weights[largest])
		total+=fitted_weights[largest]
		fitted_weights[largest]=-1.
	for slot in range(weights.size()-4,weights.size()):
		weights[slot]*=(1.-share)/total
	bones.append_array(nodes)
	for coefficient in bary:
		weights.append(coefficient*share)

# Keep wrist contact on the sewn tip. Only vertices around that seam
# receive the corrected lip transform. The loose facing still uses the
# arm-independent Free sleeve transfer.
func bind_stitched_lip(point: Vector3, joints: PackedInt32Array, weights: PackedFloat32Array, first: int) -> void:
	var side := int(point.x<0.)
	var share := 1.-smoothstep(.018,.058,point.distance_to(Cuff.STITCH[side]))
	if share<=0.:
		return
	for slot in range(first,first+8):
		if joints[slot]!=Cuff.LIP[side] or weights[slot]<=0.:
			continue
		var stitched := stitched_lip_start+side
		if share>=.999:
			joints[slot]=stitched
			return
		var smallest := first+1 if slot==first else first
		for candidate in range(first,first+8):
			if candidate!=slot and weights[candidate]<weights[smallest]:
				smallest=candidate
		var weight := weights[slot]*share
		if weight>weights[smallest]:
			weights[slot]-=weight
			joints[smallest]=stitched
			weights[slot]+=weights[smallest]
			weights[smallest]=weight
		return

var pins := PackedVector3Array()
var wake := Vector2.ZERO
var previous_pins := PackedVector3Array()

func arm_contact(point: Vector3, shoulder: Vector3, elbow: Vector3, wrist: Vector3, radius: float) -> Vector3:
	var upper := Geometry3D.get_closest_point_to_segment(point,shoulder,elbow)
	var lower := Geometry3D.get_closest_point_to_segment(point,elbow,wrist)
	var gap := point-(upper if point.distance_squared_to(upper)<point.distance_squared_to(lower) else lower)
	return gap.normalized()*maxf(0.,radius-gap.length())

# Sample the live hakama cross-section at the sleeve point's height
# and depth. The ring nodes carry the pleats, so add a narrow allowance
# for the render surface between them.
func skirt_clearance(rings: PackedVector3Array, point: Vector3, side: int) -> float:
	var height := clampf((1.006-point.y)/.0375,0.,Tube.H-1)
	var row := mini(int(height),Tube.H-2)
	var blend := height-row
	var half := Tube.W/2
	var start := side*half
	var sign_x := 1. if side==0 else -1.
	var lower := row*Tube.W
	var upper := lower+Tube.W
	var previous := rings[lower+start].lerp(rings[upper+start],blend)
	var width := 0.
	for column in range(start+1,start+half+1):
		var next := column%Tube.W
		var vertex := rings[lower+next].lerp(rings[upper+next],blend)
		var gap := vertex.z-previous.z
		if absf(gap)>.00001:
			var t := clampf((point.z-previous.z)/gap,0.,1.)
			var distance := absf(point.z-lerpf(previous.z,vertex.z,t))
			var local_edge := sign_x*lerpf(previous.x,vertex.x,t)+.038
			# Round off the pleat allowance at the front and back tangents.
			width=maxf(width,local_edge*(1.-smoothstep(0.,.014,distance)))
		previous=vertex
	return width*smoothstep(.60,.70,point.y)

func fold_line(a: int, b: int, c: int) -> void:
	var left := rest[a].distance_to(rest[b])
	var right := rest[b].distance_to(rest[c])
	fold_lines.append(Vector3i(a,b,c))
	fold_centers.append(left/(left+right))

# Resist abrupt wrinkles across two spans while the sheet can still bend
# gradually over several spans. Apply only to tight bends.
func soften_fold(line: Vector3i, center: float, gain: float) -> void:
	var a := pos[line.x]
	var b := pos[line.y]
	var c := pos[line.z]
	var fold := smoothstep(-.60,.24,(a-b).normalized().dot((c-b).normalized()))
	if fold==0.:
		return
	var left := 1.-center
	var w0 := inverse_mass[line.x]
	var w1 := inverse_mass[line.y]
	var w2 := inverse_mass[line.z]
	var inverse := 1./maxf(.001,w0*left*left+w1+w2*center*center)
	var shift := (a.lerp(c,center)-b).limit_length(.034)*(fold*gain*inverse)
	var d0 := shift*(-left*w0)
	var d1 := shift*w1
	var d2 := shift*(-center*w2)
	pos[line.x]+=d0
	pos[line.y]+=d1
	pos[line.z]+=d2
	last[line.x]+=d0*.92
	last[line.y]+=d1*.92
	last[line.z]+=d2*.92

# Use the diagonal cross product as a quad area measure. A dead zone
# allows ordinary folding while limiting severe collapse and shear.
func preserve_cell(cell: Vector4i, rest_area: float, gain: float) -> void:
	var diagonal := pos[cell.w]-pos[cell.x]
	var other := pos[cell.z]-pos[cell.y]
	var cross := diagonal.cross(other)
	var area := cross.length()
	if area<.000001:
		return
	var target := clampf(area,rest_area*.65,rest_area*1.38)
	if area==target:
		return
	var normal := cross/area
	var along := other.cross(normal)
	var across := normal.cross(diagonal)
	var w0 := inverse_mass[cell.x]
	var w1 := inverse_mass[cell.y]
	var w2 := inverse_mass[cell.z]
	var w3 := inverse_mass[cell.w]
	var denominator := (w0+w3)*along.length_squared()+(w1+w2)*across.length_squared()
	var limit := .008/maxf(along.length(),across.length())
	var factor := clampf(gain*(area-target)/maxf(.000001,denominator),-limit,limit)
	var a := along*(factor*w0)
	var b := across*(factor*w1)
	var c := across*(-factor*w2)
	var d := along*(-factor*w3)
	pos[cell.x]+=a
	pos[cell.y]+=b
	pos[cell.z]+=c
	pos[cell.w]+=d
	# A position correction should not kick the fabric on the next step.
	last[cell.x]+=a*.90
	last[cell.y]+=b*.90
	last[cell.z]+=c*.90
	last[cell.w]+=d*.90

func step(m,tube,skin: Skin,dt:float) -> void:
	# The GLB bind table and Skeleton3D use different index orders.
	if bind_ids.is_empty():
		for k in body_bind_count: bind_ids.append(m.rig.find_bone(skin.get_bind_name(k)))
	for k in body_bind_count:
		var proxy := k if k<FIT else extra_bind_start+k-FIT
		frames[proxy]=m.rig.get_bone_global_pose(bind_ids[k])*skin.get_bind_pose(k)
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
	if inertial and not reset:
		for i in previous_pins.size(): previous_pins[i]=move*previous_pins[i]
	if garment: cuff_ring.transport(frames)
	var hands: Array[Transform3D]=[]
	for side in 2:
		var tag := "L" if side==0 else "R"
		var fore: Transform3D = m.pose_space.get_bone_global_pose(m.ids["Elbow"+tag])*Transform3D(Basis.IDENTITY,-m.rest["Elbow"+tag])
		var drape: Transform3D = m.pose_space.get_bone_global_pose(m.ids["Drape"+tag])*Transform3D(Basis.IDENTITY,-m.rest["Drape"+tag])
		var palm_pose:Transform3D=m.pose_space.get_bone_global_pose(m.ids["Hand"+tag])
		if garment:
			palm_pose.basis=cuff_ring.mitten[side].basis
			fore=cuff_ring.sleeve[side]
			drape=frames[41 if side==0 else 22]
		hands.append(palm_pose)

		for c in W:
			var q := rest[side*COUNT+c]
			pins[side*W+c]=(fore*q).lerp(drape*q,drape_weights[side*COUNT+c])
		if free_sleeve:
			# Only the anatomical sleeve frame supplies the wrist tether.
			# The auxiliary Drape animation does not pull the free panel.
			pins[(side+1)*W-1]=fore*rest[side*COUNT+W-1]
		if hanging_sleeve:
			# The inside of the hanging pocket is sewn to the underarm
			# cloth. Use its last solved sample in the current frame.
			var seam := side*PANEL+C+4
			var anchor := (frames[23 if side==0 else 4]*bag_rest[seam]) if reset else move*net[seam]
			var offset := rest[side*COUNT]-bag_rest[seam]
			# Match the two panels at the same depth. Their older, separate
			# bind coordinates leave a rearward spacer at this joint.
			offset.z=0.
			pins[side*W]=anchor+belt.basis*offset
			if seam_study:
				# Compare a common fitted frame for the two upper corners.
				# The hanging rows still use world-space Verlet integration.
				pins[side*W]=fore*rest[side*COUNT]
	if continuous:
		var shoulders: Array[Vector3] = []
		var bind_shoulders: Array[Vector3] = []
		var palm_tips := PackedVector3Array()
		for side in ["L","R"]:
			shoulders.append(m.pose_space.get_bone_global_pose(m.ids["Arm"+side]).origin)
			bind_shoulders.append(m.rest["Arm"+side])
			if continuous.sweep_faces:
				# Only contact geometry. Never use these as cloth targets.
				for finger in ["Middle","Index","Little","Thumb"]:
					palm_tips.append(m.pose_space.get_bone_global_pose(m.ids[finger+".02."+side]).origin)
		continuous.tick(frames,belt,cuff_ring.sleeve,shoulders,hands,bind_shoulders,dt,move,
			prev.basis.inverse()*Vector3.DOWN,reset,tube.draft,tube.extra_airflow,
			func(point: Vector3,side: int) -> float: return skirt_clearance(tube.pos,point,side),self,world,palm_tips)
	solve(tube,dt,belt,move,reset,hands)

# The pins carry the sewn edge. No arm transform is applied to free rows.
# For the fixed-seam test, the colliders can be swept independently.
func solve(tube,dt:float,belt:Transform3D,move:Transform3D,reset:bool,hands:Array[Transform3D]) -> void:
	var inv := belt.affine_inverse()
	var mass_inverse: float = 1./pocket.mass_ratio
	var wind_gain: float = pocket.wind_gain*mass_inverse
	var inertia: float = pocket.inertia_gain
	var damping: float = pocket.damping_per_s
	var bend_strength: float = pocket.bend_strength
	var body_width: float = pocket.torso_width_m
	var left_clearance: float = pocket.left_palm_clearance_m
	var right_clearance: float = pocket.right_palm_clearance_m
	for i in rest.size():
		var k := (i/COUNT)*W+i%W
		if reset:
			pos[i]=pins[k]+belt.basis*(rest[i]-rest[(i/COUNT)*COUNT+i%W])
			last[i]=pos[i]
		elif inertial:
			# Re-express both world-space samples in the new skeleton frame.
			# The moving seams and colliders are the only sources of arm motion.
			pos[i]=move*pos[i]
			last[i]=move*last[i]
		else:
			var delta := ((move*pos[i]-pos[i])*(.12*inertia)).limit_length(.045)
			pos[i]+=delta
			last[i]+=delta
	if reset:
		previous_pins=pins.duplicate()
		wake=Vector2.ZERO
	if garment and not inertial:
		# Directional loading from the actual sewn edge, in waist space.
		for side in 2:
			var travel := Vector3.ZERO
			for k in range(side*W,side*W+W): travel+=pins[k]-previous_pins[k]
			var flow := clampf(travel.dot(belt.basis.z)/(W*maxf(.004,dt)*1.45),-1.,1.)
			wake[side]=lerpf(wake[side],flow,1.-exp(-dt*15.))
	var sub := clampi(ceili(90.*dt),1,9)
	var h := clampf(dt/sub,.001,.012)
	var up := prev.basis.inverse()*Vector3.UP
	var draft: float = tube.draft if garment and tube.extra_airflow else 0.
	var frame_lift: float = tube.frame_lift if draft>0. else 0.
	for iteration in sub:
		for i in rest.size():
			var k := (i/COUNT)*W+i%W
			var top := (i/COUNT)*COUNT+i%W
			if sewn(i,W,COUNT):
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
			var follow := 1. - pocket_release[i]
			var force := -up*9.81 if inertial else Vector3.DOWN*9.81
			if not inertial:
				force+=(shape-pos[i])*((245.*follow+support[i]*1250.)*mass_inverse)
				var pin_v := (pins[k]-previous_pins[k])/maxf(.004,dt)
				force.z+=clampf(pin_v.z,-2.2,2.2)*(10.*follow)
			if draft>.002:
				# Wind enters the free lower pocket from below. The sewn
				# edge and fitted cuff remain on the arm; clearance runs below.
				var opening := smoothstep(.16,1.,f)
				var outward := belt.basis.x*(1. if i<COUNT else -1.)
				var advance := clampf(draft-v.dot(up)/h*.62,0.,7.5)
				var vent := 1.-smoothstep(.058,.128,(pos[i]-shape).dot(up))
				force += (up*(2.1*advance*advance*vent+frame_lift)+outward*.82*advance*advance)*(opening*wind_gain)
			pos[i]+=v.limit_length(6.*h)*exp(-damping*(1.-pocket_release[i]*.35)*h)+force*h*h
		for iteration2 in 3:
			for e in links:
				var i := int(e.x)
				var j := int(e.y)
				var d := pos[j]-pos[i]
				d *= (1.-e.z/maxf(.00001,d.length()))*e.w
				if inertial:
					var sum := inverse_mass[i]+inverse_mass[j]
					if sum>0.:
						pos[i]+=d*(inverse_mass[i]/sum)
						pos[j]-=d*(inverse_mass[j]/sum)
				elif sewn(j,W,COUNT): pos[i]+=d
				else:
					pos[i]+=d*.5
					pos[j]-=d*.5
			if woven_sleeve:
				for c in cloth_cells.size():
					preserve_cell(cloth_cells[c],rest_areas[c],bend_strength*1.65)
				for line in fold_lines.size():
					soften_fold(fold_lines[line],fold_centers[line],bend_strength)
			if hanging_sleeve:
				# Slack at the wrist-side mouth lets the weight hang from
				# the seam. The visible cuff still wraps the arm.
				for side in 2:
					var rim := (side+1)*W-1
					var edge := side*COUNT+W-1
					var support_point := previous_pins[rim].lerp(pins[rim],float(iteration+1)/sub)
					var distance := pos[edge]-support_point
					var correction := distance.limit_length(.075)-distance
					if shaped_sleeve:
						# The fitted lip follows the wrist. The loose pocket can
						# slide away when the wrist is beyond the sewn edge's reach.
						var excess := support_point.distance_to(pos[side*COUNT])-sewn_reach[edge]
						correction*=1.-smoothstep(.034,.105,excess)
					pos[edge]+=correction
					last[edge]+=correction*.82
			for i in rest.size():
				if sewn(i,W,COUNT): continue
				var side := i/COUNT
				var s := 1. if side==0 else -1.
				if woven_sleeve:
					# Neighboring links can take several steps to carry tension
					# across the sheet at sprint speed. This loose maximum is
					# measured along the resting cloth from its sewn corner.
					var reach := pos[i]-pos[side*COUNT]
					var slack := .044 if shaped_sleeve else .055
					var reach_ratio := 1.12
					if material_study:
						slack=.006
						reach_ratio=1.025
					var tension := (reach.limit_length(sewn_reach[i]*reach_ratio+slack)-reach)*.74
					pos[i]+=tension
					last[i]+=tension*.92
				var top := side*COUNT+i%W
				var row := float((i%COUNT)/W)/(H-1)
				if inertial:
					# Keep the hanging cloth from folding into the mouth at a
					# sharp turn. This bound acts only along gravity, and gives
					# way during descent so the wind can lift the free edge.
					var drop := (rest[top]-rest[i]).y
					var allowance := lerpf(.70,.47,smoothstep(.6,5.,draft))
					var fold := maxf(0.,drop*allowance+(pos[i]-pos[top]).dot(up))
					var settle := -up*(fold*.34)
					pos[i]+=settle
					last[i]+=settle*.65
				var line := pos[top].lerp(pos[top+COUNT-W],row)
				if garment and not inertial:
					# Allow a bowed cross section between the two edges;
					# the centre trails at reversal. Zero at rim and hem.
					var across := float(i%W)/(W-1)
					var arch := 4.*across*(1.-across)
					var lag := wake[side]
					line+=belt.basis*Vector3(s*arch*(.004+.010*absf(lag)),0.,-(.002+.007*arch)*lag)*(4.*row*(1.-row))*(1.-smoothstep(.05,1.,tube.draft))
				if not inertial:
					var bend := (line-pos[i])*bend_strength
					pos[i]+=bend
					last[i]+=bend*.85
				# Maintain pocket width without welding the two free edges.
				var first := i-i%W
				var u := float(i%W)/(W-1)
				var chord := span(rest[i].y,side).y
				var mid := (pos[first]+pos[first+W-1])*.5
				var stretch := (pos[i]-mid).dot(belt.basis.z)
				if not inertial:
					var unfold := belt.basis.z*((u-.5)*chord-stretch)*.48
					pos[i]+=unfold
					last[i]+=unfold*.90
				var p := inv*pos[i]
				# Conservative trunk, live skirt side rail and scabbard limits.
				var width := body_width*(1.-smoothstep(.13,.38,absf(p.z)))*smoothstep(.48,.71,p.y)*(1.-smoothstep(.95,1.21,p.y))
				if inertial: width+=.012*smoothstep(.55,.78,p.y)*(1.-smoothstep(.9,1.06,p.y))
				if p.y>.6 and p.y<1.05 and absf(p.z)<.4:
					# The scabbard side still uses its fitted skirt envelope.
					# The right sleeve can pass the side pleats at their actual depth.
					if inertial and side==1:
						width=maxf(width,skirt_clearance(tube.pos,p,side))
					else:
						var row_id := clampi(roundi((1.006-p.y)/.0375),0,tube.H-1)
						var outer: Vector3 = tube.pos[row_id*tube.W+(tube.W/4 if side==0 else 3*tube.W/4)]
						var clearance := 1.-smoothstep(.104,.273,absf(outer.z-p.z))
						width=maxf(width,(s*outer.x+.124)*clearance*smoothstep(.60,.7,p.y))
				if side==1 and not inertial: width+=.036*smoothstep(.68,.81,p.y)*(1.-smoothstep(.04,.28,absf(p.z)))
				p.x=s*maxf(p.x*s,width)
				if side == 0:
					p += Aoi.push(p)
				var correction := belt*p-pos[i]
				pos[i]+=correction
				# The body projection resolves overlap without adding an impulse.
				last[i]+=correction*(1. if shaped_sleeve else .8)
				# The pocket can slide past either side of the hand in Hanging.
				if contact:
					var hand := hands[side]
					var end := hand.origin-hand.basis.y*.168
					var closest := Geometry3D.get_closest_point_to_segment(pos[i],hand.origin,end)
					var distance := pos[i].distance_to(closest)
					if hanging_sleeve:
						var hand_push := (pos[i]-closest).normalized()*maxf(0.,.051-distance)
						pos[i]+=hand_push
						last[i]+=hand_push*.89
					elif distance<.238:
						var n := -hand.basis.z
						var push := maxf(0.,(left_clearance if side==0 else right_clearance)-(pos[i]-hand.origin).dot(n))*(1.-smoothstep(.108,.211,distance))
						pos[i]+=n*push
						last[i]+=n*push*.89
		if shaped_sleeve:
			limit_material_spans()
		old_h=h
	if garment:
		garment.step(tube,dt,move,reset,frames,wake)
		shell.step(frames,dt,reset,move,prev.basis.inverse()*Vector3.DOWN)
		hang(dt,-up,reset,move,draft,frame_lift)
		if contact: palm(belt)
		if material_study:
			# The underarm and palm projections can extend the cloth again.
			limit_material_spans()
		cuff_ring.solve(frames,dt,reset,move,prev.basis.inverse()*Vector3.DOWN)
	for i in rest.size():
		var basis := belt.basis
		if shaped_sleeve:
			basis=lower_panel_basis(i,basis)
		frames[FIT+i]=Transform3D(basis,pos[i]-basis*rest[i])
	if woven_sleeve:
		for side in 2:
			frames[stitched_lip_start+side]=frames[Cuff.LIP[side]]
	if garment and contact:
		var left_lip := frames[Cuff.LIP[0]]
		var right_lip := frames[Cuff.LIP[1]]
		cuff_ring.facing(frames)
		cuff_ring.left_facing(frames)
		cuff_ring.hanging_edge(frames,dt,reset,move,prev.basis.inverse()*Vector3.DOWN,not free_sleeve)
		if woven_sleeve:
			for side in 2:
				frames[stitched_lip_start+side]=frames[Cuff.LIP[side]]
		if free_sleeve:
			# The ring still receives local wrist contact. The old lip
			# offsets would also move the loose facing via its skin weights.
			frames[Cuff.LIP[0]]=left_lip
			frames[Cuff.LIP[1]]=right_lip
	for k in frames.size():
		set_bone_pose_position(k,frames[k].origin)
		set_bone_pose_rotation(k,frames[k].basis.get_rotation_quaternion())

# The inner edge mixes fitted and simulated influences. A node alone
# can clear the hand even though the interpolated material cuts into it.
# Rest probe from the exported right pocket, against the palm on bind 6.
func palm(belt:Transform3D) -> void:
	const PALM:=Vector3(-.2935,.883,-.023)
	const NORMAL:=Vector3(.97113,-.20538,-.1199)
	const GRID:=[57,58,63,64]
	const MIX:=[.140785,.113587,.099154,.079998]
	var edge_point: Vector3 = Cuff.STITCH[1]
	var sample:Vector3=(frames[52]*edge_point)*.370038+(frames[22]*edge_point)*.07658+(frames[76]*edge_point)*.061378+(frames[53]*edge_point)*.05848
	for i in 4:
		var j:int=GRID[i]
		sample+=(pos[j]+belt.basis*(edge_point-rest[j]))*MIX[i]
	var delta:=cuff_ring.mitten[1].affine_inverse()*sample-PALM
	var d:=delta.dot(NORMAL)
	if d>=.006 or d<-.018: return
	var edge:=1.-smoothstep(.009,.025,(delta-NORMAL*d).length())
	var push:=cuff_ring.mitten[1].basis*NORMAL*(.006-d)*edge/.433524
	for j in GRID:
		pos[j]+=push
		last[j]+=push*.94


# Keep the rounded end of both cloth faces continuous with the fitted opening.
# The same modest rest adjustment applies to both LODs and preserves seam weights.
func rounded_hem(point: Vector3, mobility: float) -> Vector3:
	var weight := smoothstep(.72,.98,mobility)*(1.-smoothstep(.59,.82,point.y))
	var rail := span(point.y,int(point.x<0.))
	var center := rail.x+rail.y*.50
	point.z+=(point.z-center)*(.54*weight)
	point.y+=.012*weight*(1.-smoothstep(.52,.69,point.y))
	return point

func hem_normal(point: Vector3, shaped: Vector3, normal: Vector3) -> Vector3:
	const STEP := .001
	var px := point+Vector3.RIGHT*STEP
	var py := point+Vector3.UP*STEP
	var pz := point+Vector3.BACK*STEP
	var gradient := Basis(
		(rounded_hem(px,coordinate(px).z)-shaped)/STEP,
		(rounded_hem(py,coordinate(py).z)-shaped)/STEP,
		(rounded_hem(pz,coordinate(pz).z)-shaped)/STEP)
	return (gradient.inverse().transposed()*normal).normalized() if gradient.determinant()>.1 else normal

func register_material_span(a: int, b: int) -> void:
	var step := W if a%W==b%W else (1 if a/W==b/W else 0)
	if step==0:
		# A rectangular cell can also lengthen along either bias.
		if material_study and absi(a%W-b%W)==1 and absi(a/W-b/W)==1:
			strain_edges.append(Vector3(a,b,rest[a].distance_to(rest[b])*1.03+.0006))
		return
	var length := 0.
	for i in range(mini(a,b),maxi(a,b),step):
		length+=rest[i].distance_to(rest[i+step])
	var limit := length*1.02+.0005 if material_study else length*1.09+.0015
	strain_edges.append(Vector3(a,b,limit))

func limit_material_spans() -> void:
	# Constrain extension along the cloth in both directions. A bent span
	# can shorten freely. Alternate the traversal to carry the tension back.
	for sweep in (8 if material_study else 2):
		for index in strain_edges.size():
			var edge := strain_edges[index if sweep%2==0 else strain_edges.size()-index-1]
			var a := int(edge.x)
			var b := int(edge.y)
			var delta := pos[b]-pos[a]
			var distance := delta.length()
			if distance<=edge.z:
				continue
			var mobility := inverse_mass[a]+inverse_mass[b]
			if mobility<=0.:
				continue
			var correction := delta*(.95*(1.-edge.z/distance)/mobility)
			var first := correction*inverse_mass[a]
			var second := correction*inverse_mass[b]
			pos[a]+=first
			pos[b]-=second
			last[a]+=first*.68
			last[b]-=second*.68

func patch_basis(points: PackedVector3Array, i: int, radius: int) -> Basis:
	var row := (i%COUNT)/W
	var column := i%W
	var across := points[i+mini(radius,W-1-column)]-points[i-mini(radius,column)]
	var lift := points[i-W*mini(radius,row)]-points[i+W*mini(radius,H-1-row)]
	var z := across.normalized()
	var normal := lift.cross(z)
	if normal.length_squared()<1e-10:
		return Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
	var x := normal.normalized()
	return Basis(x,z.cross(x).normalized(),z)

func lower_panel_basis(i: int, fallback: Basis) -> Basis:
	# Rotate the offsets on both faces with the cloth itself. The wider
	# span keeps narrow folds from making neighboring normals jump.
	var patch := patch_basis(pos,i,1)
	var span_patch := patch_basis(pos,i,2)
	var local := patch*patch_bind_inverse[i]
	var wide := span_patch*span_bind_inverse[i]
	if wide.determinant()>.5:
		return wide.orthonormalized().slerp(local.orthonormalized(),.60) if local.determinant()>.5 else wide
	return local if local.determinant()>.5 else fallback
