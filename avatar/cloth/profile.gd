extends RefCounted

const CONTRACT := "res://avatar/cloth/contract.json"
const BASE_PATH := "res://avatar/cloth/traveler-default.json"
const WOVEN_PATH := "res://avatar/cloth/traveler-woven-sleeve.json"
const SHAPED_PATH := "res://avatar/cloth/traveler-woven-shaped.json"

static var baseline: RefCounted
static var contract := {}

var id: String
var label: String
var regions := {}
var collision_roles: Dictionary
var inertial_sleeve := false
var woven_sleeve := false
var shaped_sleeve := false

static func standard() -> RefCounted:
	if not baseline:
		baseline = read(BASE_PATH)
	return baseline

static func read(path: String) -> RefCounted:
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var problem := error_for(result)
	if not problem.is_empty():
		push_error("Cloth profile %s: %s" % [path,problem])
		return null
	var profile := new()
	profile.id = result.id
	profile.label = result.label
	profile.collision_roles = result.colliders
	var sleeve_solver: String = result.get("sleeve_solver","fitted")
	profile.shaped_sleeve = sleeve_solver=="woven-shaped"
	profile.woven_sleeve = sleeve_solver=="woven" or profile.shaped_sleeve
	profile.inertial_sleeve = sleeve_solver=="inertial" or profile.woven_sleeve
	for name: String in result.regions:
		var raw: Dictionary = result.regions[name]
		var area := {"rest":PackedVector3Array(),"support":PackedFloat32Array(),
			"free":PackedFloat32Array(),"drape":PackedFloat32Array(),"links":[],
			"material":raw.material}
		for point: Array in raw.points:
			area.rest.append(Vector3(point[1],point[2],point[3]))
			area.free.append(point[5])
			area.support.append(point[6])
			area.drape.append(point[7])
		for edge: Array in raw.links:
			area.links.append(Vector3(edge[0],edge[1],edge[2]))
		profile.regions[name] = area
	return profile

static func number(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(value) and value>=low and value<=high

static func error_for(data: Variant) -> String:
	if contract.is_empty():
		var schema: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTRACT))
		if not schema is Dictionary:
			return "missing solver topology contract"
		contract = schema
	if not data is Dictionary:
		return "invalid JSON"
	if data.get("sleeve_solver","fitted") not in ["fitted","inertial","woven","woven-shaped"]:
		return "unsupported sleeve solver"
	for field in ["schema","binding","unit","axes","colliders"]:
		if data.get(field)!=contract[field]:
			return "unsupported or missing "+field
	var name: Variant = data.get("id")
	var label_text: Variant = data.get("label")
	if not name is String or name.is_empty() or not label_text is String or label_text.strip_edges().is_empty() or label_text.length()>60:
		return "invalid identifier or label"
	var areas: Variant = data.get("regions")
	if not areas is Dictionary or areas.size()!=contract.regions.size():
		return "missing named proxies"
	for id_key: String in contract.regions:
		var region: Variant = areas.get(id_key)
		var spec: Dictionary = contract.regions[id_key]
		if not region is Dictionary or region.get("topology")!=spec.topology:
			return id_key+" topology does not match"
		var material: Variant = region.get("material")
		if not material is Dictionary or material.size()!=spec.material.size():
			return id_key+" missing material fields"
		for key: String in spec.material:
			var bounds: Array = spec.material[key]
			if not number(material.get(key),bounds[1],bounds[2]):
				return id_key+" invalid "+key
		var points: Variant = region.get("points")
		var links: Variant = region.get("links")
		if not points is Array or points.size()!=spec.points or not links is Array or links.size()!=spec.links:
			return id_key+" proxy sizes do not match"
		var tokens := PackedStringArray([str(points.size())])
		var rest := PackedVector3Array()
		for index in points.size():
			var p: Variant = points[index]
			if not p is Array or p.size()!=8 or not number(p[0],index,index):
				return id_key+" invalid point ID"
			for j in range(1,8):
				if not number(p[j],-2. if j<4 else 0.,2. if j<4 else 1.):
					return id_key+" invalid point property"
			if absf(p[4]+p[5]-1.)>1e-5 or (p[7]>0. and (id_key!="sleeve_pockets" or p[4]<.999)):
				return id_key+" invalid sewing weights"
			if p[4]>.999:
				tokens.append(str(index))
			rest.append(Vector3(p[1],p[2],p[3]))
		tokens.append("|")
		for edge: Variant in links:
			if not edge is Array or edge.size()!=3 or not number(edge[0],0,points.size()-1) or not number(edge[1],0,points.size()-1) or not number(edge[2],.001,1):
				return id_key+" invalid constraint"
			var from := int(edge[0])
			var to := int(edge[1])
			if edge[0]!=from or edge[1]!=to or rest[from].distance_squared_to(rest[to])<1e-10:
				return id_key+" invalid constraint endpoints"
			tokens.append("%d:%d"%[from,to])
		if ";".join(tokens).sha256_text()!=spec.topology:
			return id_key+" sewing/constraint IDs do not match"
	return ""
