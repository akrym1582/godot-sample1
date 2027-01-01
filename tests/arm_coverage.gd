extends RefCounted
## Sample the same original arm vertices through reversal and landing.
## Regular rays exclude hands and fingers. The separate face diagnostic
## retains all original indices to intersect triangles by dominant joint.
var vertices:=PackedInt32Array()
var segments:=PackedInt32Array()
var garment:=PackedInt32Array()
var faces:=PackedInt32Array()
var skin:Array
var cloth:Array
var arm_names:=[&"LeftUpperArm",&"LeftLowerArm",&"RightUpperArm",&"RightLowerArm"]

func _init(model, near: bool, contact_faces := false, full_draw := false) -> void:
	var piece:MeshInstance3D=model.meshes[2]
	skin=piece.mesh.surface_get_arrays(0)
	cloth=model.coat.mesh.mesh.surface_get_arrays(0)
	var joints:=PackedInt32Array()
	for i in piece.skin.get_bind_count():
		joints.append(arm_names.find(piece.skin.get_bind_name(i)))
	var stride:int=skin[10].size()/skin[0].size()
	for i in skin[0].size():
		for k in range(i*stride,(i+1)*stride):
			if contact_faces:
				var j:int=i*stride
				for slot in range(j,j+stride):
					if skin[11][slot]>skin[11][j]: j=slot
				var name:String=piece.skin.get_bind_name(skin[10][j])
				vertices.append(i)
				var part:=1 if "LowerArm" in name else 0
				for tag in ["Hand","Thumb","Index","Middle","Little","Ring"]:
					if tag in name: part=2
				segments.append(part)
				break
			var seg:=joints[skin[10][k]]
			if seg>=0 and skin[11][k]>.70:
				vertices.append(i)
				segments.append(seg)
				break
	var remap:=PackedInt32Array()
	remap.resize(cloth[0].size())
	remap.fill(-1)
	if full_draw:
		for i in cloth[0].size():
			remap[i]=i
			garment.append(i)
	else:
		for pair in model.coat.continuous.binding["near" if near else "far"]:
			for side in 2:
				remap[pair[side]]=garment.size()
				garment.append(pair[side])
	for i in range(0,cloth[12].size(),3):
		var a:=remap[cloth[12][i]]
		var b:=remap[cloth[12][i+1]]
		var c:=remap[cloth[12][i+2]]
		if mini(a,mini(b,c))>=0:
			faces.append(a)
			faces.append(b)
			faces.append(c)

func sample(model) -> Array:
	var piece:MeshInstance3D=model.meshes[2]
	var rig:=piece.get_node(piece.skeleton) as Skeleton3D
	var transforms:Array[Transform3D]=[]
	for i in piece.skin.get_bind_count():
		var name:=piece.skin.get_bind_name(i)
		var bone:=rig.find_bone(name) if name!=&"" else piece.skin.get_bind_bone(i)
		transforms.append(rig.get_bone_global_pose(bone)*piece.skin.get_bind_pose(i))
	var stride:int=skin[10].size()/skin[0].size()
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	for i in vertices:
		var x:=Vector3.ZERO
		var n:=Vector3.ZERO
		for k in range(i*stride,(i+1)*stride):
			var tr:=transforms[skin[10][k]]
			x+=(tr*skin[0][i])*skin[11][k]
			n+=(tr.basis*skin[1][i])*skin[11][k]
		points.append(x)
		normals.append(n.normalized())
	var rendered:=PackedVector3Array()
	for i in garment:
		var p:=Vector3.ZERO
		for k in range(i*8,i*8+8):
			p+=(model.coat.frames[cloth[10][k]]*cloth[0][i])*cloth[11][k]
		rendered.append(p)
	return [points,normals,rendered]
