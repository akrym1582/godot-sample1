extends SceneTree

const BOOK = preload("res://wardrobe/catalog.tres")
const PATH := "user://broken-wardrobe.json"
var failures := 0

func expect(ok: bool,reason: String) -> void:
	if not ok:
		push_error(reason)
		failures += 1

func _initialize() -> void:
	var normal := BOOK.defaults()
	for data: String in ["","{","null","[]","{}".repeat(1200),'{"version":2,"parts":{"Hair":"Bob"}}',
		'{"version":true,"parts":{}}','{"version":1,"parts":[1]}','{"version":1,"parts":{"Hair":{},"Skin":"xx","Pin":42}}']:
		var file := FileAccess.open(PATH,FileAccess.WRITE)
		file.store_string(data)
		file.close()
		expect(BOOK.restore(PATH)==normal,"invalid save")
	var file := FileAccess.open(PATH,FileAccess.WRITE)
	file.store_string('{"version":1,"parts":{"Hair":"Retired","Jacket":"Oracle","Extra":3}}')
	file.close()
	var restored := BOOK.restore(PATH)
	expect(restored.Jacket=="Oracle" and restored.Hair==normal.Hair and restored.size()==normal.size(),"obsolete IDs")
	expect(BOOK.commit(normal,PATH),"replace")
	expect(not BOOK.commit({},PATH) and BOOK.restore(PATH)==normal,"reject incomplete")
	DirAccess.remove_absolute(PATH)
	if failures==0:
		print("PASS corrupt, oversized, versioned, stale and incomplete saves")
	quit(1 if failures else 0)
