extends Resource

# Stable model IDs double as keys for the procedural mesh and thumbnail builders.
@export var models: Dictionary
@export var palettes: Dictionary
const FILE := "user://wardrobe.json"
const LIMIT := 2048

func options(slot: String) -> Array:
	return models[slot] if models.has(slot) else palettes[slot]

func defaults() -> Dictionary:
	var result := {}
	for slot in models.keys()+palettes.keys():
		result[slot] = options(slot)[0]
	return result

func restore(path: String = FILE) -> Dictionary:
	var result := defaults()
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length()>LIMIT:
		return result
	var json := JSON.new()
	if json.parse(file.get_as_text(),false)!=OK:
		return result
	var data: Variant = json.data
	if not data is Dictionary or typeof(data.get("version")) not in [TYPE_INT,TYPE_FLOAT] or data.version!=1:
		return result
	var parts: Variant = data.get("parts")
	if parts is Dictionary:
		for slot in result:
			if parts.get(slot) is String and parts[slot] in options(slot):
				result[slot] = parts[slot]
	return result

func commit(parts: Dictionary,path: String = FILE) -> bool:
	var clean := defaults()
	for slot in clean:
		if not parts.get(slot) is String or not parts[slot] in options(slot):
			return false
		clean[slot] = parts[slot]
	var temp := path+".tmp"
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if not file:
		return false
	var bytes := JSON.stringify({"version":1,"parts":clean}).to_utf8_buffer()
	if bytes.size()>LIMIT or not file.store_buffer(bytes):
		return false
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	return ok and DirAccess.rename_absolute(temp,path)==OK
