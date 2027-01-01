extends RefCounted

const Profiles := preload("res://avatar/cloth/profile.gd")
const MANIFEST := "res://motion_lab/models.json"
const RESEARCH_MANIFEST := "res://motion_lab/research-models.json"
const SETUP := "Tailored D assets are missing. Run: bash scripts/prepare-d.sh"
const PARTS := ["Silk","Locks","Skin","Blink"]

static var registry := {}

static func research_enabled() -> bool:
	return (OS.is_debug_build() and FileAccess.file_exists(RESEARCH_MANIFEST)
		and "--cloth-research" in OS.get_cmdline_user_args())

static func read() -> Dictionary:
	if not registry.is_empty():
		return registry
	var path := RESEARCH_MANIFEST if research_enabled() else MANIFEST
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := error_for(data)
	if not problem.is_empty():
		push_error("Motion Lab model registry: "+problem)
		return {}
	# The old opt-in trial is available only in the research launcher.
	if research_enabled() and "--bag-trial" in OS.get_cmdline_user_args():
		var trial: Dictionary = {}
		for entry: Dictionary in data.models:
			if entry.id=="traveler-woven-shaped":
				trial=entry.duplicate(true)
				break
		if trial.is_empty() or not ClassDB.class_exists("SleevePanel") or Engine.physics_ticks_per_second!=60:
			push_error("D trial needs the native panel, 60 Hz physics and the rounded profile")
			return {}
		trial.id="traveler-pocket-d"
		trial.label="Traveler · Bag sleeve D"
		data.models.append(trial)
		data.default=trial.id
		if not error_for(data).is_empty():
			push_error("Invalid D registration")
			return {}
	if not research_enabled() and (data.default!="traveler-pocket-d" or data.models.size()!=1
			or not data.models[0].get("native_bag",false)):
		push_error("Standard IslandLife requires the single Tailored D model.")
		return {}
	for entry: Dictionary in data.models:
		if not entry.get("native_bag", false):
			continue
		if data.models.size()!=1 or data.default!=entry.id or entry.id!="traveler-pocket-d":
			push_error("Invalid packaged sleeve registration")
			return {}
		if not ClassDB.class_exists("SleevePanel") or Engine.physics_ticks_per_second!=60:
			push_error(SETUP if not ClassDB.class_exists("SleevePanel") else "Tailored D requires 60 Hz physics.")
			return {}
		if (not FileAccess.file_exists("res://panel/bag.json")
				or not ResourceLoader.exists(entry.near,"PackedScene")
				or not ResourceLoader.exists(entry.far,"PackedScene")):
			push_error(SETUP)
			return {}
	registry = data
	return registry

static func default_model() -> Dictionary:
	var catalog := read()
	if not catalog.is_empty():
		for model: Dictionary in catalog.models:
			if model.id==catalog.default:
				return model
	return {}

static func error_for(data: Variant) -> String:
	if not data is Dictionary or data.get("schema")!=1:
		return "unsupported schema"
	var canonical: Variant = data.get("standard_bones")
	var extras: Variant = data.get("auxiliary_bones")
	if not canonical is Array or canonical.size()!=56 or not extras is Array or extras.size()!=35:
		return "invalid 56+35 rig contract"
	if not data.get("rest_sha256") is String or data.rest_sha256.length()!=64:
		return "missing canonical rest transform digest"
	var ids := {}
	var default_id: Variant = data.get("default")
	var models: Variant = data.get("models")
	if not models is Array or models.is_empty() or not data.get("lod_layout") is Dictionary:
		return "no compatible models registered"
	for key in ["near","far"]:
		var layout: Variant = data.lod_layout.get(key)
		if not layout is Dictionary or not layout.get("silk_vertices") is float or not layout.get("indices_sha256") is String:
			return "missing LOD layout"
	for model: Variant in models:
		if not model is Dictionary:
			return "invalid entry"
		var id: Variant = model.get("id")
		if not id is String or id.is_empty() or ids.has(id) or not model.get("label") is String:
			return "missing, invalid or duplicate model ID"
		var capabilities: Variant = model.get("capabilities")
		if not capabilities is Dictionary or capabilities.get("motion_lab")!=true or capabilities.get("cloth")!=true:
			return id+": unsupported capabilities"
		if model.get("rig")!="traveler_bind_v1" or model.get("collision_binding")!="traveler_cloth_v1":
			return id+": unsupported rig or collision mapping"
		var drape: Variant = model.get("underarm_drape",false)
		var hanging: Variant = model.get("hanging_sleeve",false)
		var cloth_path: Variant = model.get("cloth_profile")
		var woven: bool = cloth_path in [Profiles.WOVEN_PATH,Profiles.SHAPED_PATH]
		if not drape is bool or not hanging is bool or ((drape or hanging) and not woven and cloth_path!="res://avatar/cloth/traveler-inertial-study.json"):
			return id+": sleeve studies require an inertial cloth profile"
		var free_sleeve: Variant = model.get("free_sleeve",false)
		if not free_sleeve is bool or (free_sleeve and not hanging):
			return id+": free sleeve requires the hanging sleeve constraints"
		if woven and not (drape and hanging and free_sleeve):
			return id+": woven cloth requires the full free sleeve constraints"
		for key in ["near","far","cloth_profile"]:
			var path: Variant = model.get(key)
			if model.get("native_bag", false) and key!="cloth_profile":
				var body := "Traveler.scn" if key=="near" else "TravelFar.scn"
				if id!="traveler-pocket-d" or path!="res://panel/bodies/"+body:
					return id+": invalid native Traveler body "+key
				continue
			var prefix := "res://avatar/cloth/" if key=="cloth_profile" else "res://avatar/humanoid/"
			if not path is String or path.get_base_dir()+"/"!=prefix or path.get_extension()!=("json" if key=="cloth_profile" else "scn"):
				return id+": invalid packaged resource "+key
		ids[id]=capabilities.get("game_test")==true
	if not ids.get(default_id,false):
		return "default registration needs Game test capability"
	return ""

static func body_error(body: Node3D, near: bool, entry: Dictionary) -> String:
	var catalog := read()
	var skeleton := body.get_node_or_null("Skeleton3D") as Skeleton3D
	if not skeleton or skeleton.get_bone_count()!=91:
		return "expected the 91-bone character skeleton"
	var hierarchy := PackedStringArray()
	for i in skeleton.get_bone_count():
		hierarchy.append("%s:%d"%[skeleton.get_bone_name(i),skeleton.get_bone_parent(i)])
	if ";".join(hierarchy).sha256_text()!=catalog.hierarchy_sha256:
		return "bone hierarchy does not match the animation and cloth adapter"
	if rest_digest(skeleton)!=catalog.rest_sha256:
		return "bone rest transforms do not match the animation and cloth adapter"
	for bone: String in catalog.standard_bones+catalog.auxiliary_bones:
		if skeleton.find_bone(bone)<0:
			return "unmapped skeleton bone "+bone
	for bone: String in entry.get("required_colliders",[]):
		if skeleton.find_bone(bone)<0:
			return "missing collider "+bone
	for name: String in PARTS:
		var piece := skeleton.get_node_or_null(name) as MeshInstance3D
		if not piece or not piece.skin or not piece.mesh or piece.mesh.get_surface_count()!=1:
			return "missing skinned part "+name
		for i in piece.skin.get_bind_count():
			if skeleton.find_bone(piece.skin.get_bind_name(i))<0:
				return "unknown skin binding in "+name
	var fabric := skeleton.get_node("Silk") as MeshInstance3D
	var layout: Dictionary = catalog.lod_layout["near" if near else "far"]
	var indices: PackedInt32Array = fabric.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	if fabric.mesh.surface_get_array_len(0)!=int(layout.silk_vertices) or indices.to_byte_array().hex_encode().sha256_text()!=layout.indices_sha256:
		return "cloth mesh topology does not match the registered LOD"
	return ""

static func rest_digest(skeleton: Skeleton3D) -> String:
	var values := PackedInt32Array()
	for i in skeleton.get_bone_count():
		var rest := skeleton.get_bone_rest(i)
		for axis: Vector3 in [rest.basis.x,rest.basis.y,rest.basis.z,rest.origin]:
			for value: float in [axis.x,axis.y,axis.z]:
				values.append(roundi(value*1000000.))
	return values.to_byte_array().hex_encode().sha256_text()

static func lod_bind_error(far: Node3D, near: Node3D) -> String:
	for part: String in PARTS:
		var a: Skin = far.get_node("Skeleton3D/"+part).skin
		var b: Skin = near.get_node("Skeleton3D/"+part).skin
		if a.get_bind_count()!=b.get_bind_count():
			return "different skin bind counts for "+part
		for i in a.get_bind_count():
			if a.get_bind_name(i)!=b.get_bind_name(i) or not a.get_bind_pose(i).is_equal_approx(b.get_bind_pose(i)):
				return "LOD bind order or transform mismatch for "+part
	return ""
