extends SceneTree

func _initialize() -> void:
	const Notices = preload("res://notices.gd")
	var file := FileAccess.open(Notices.FILE,FileAccess.WRITE)
	if not file or not file.store_string(Notices.compose()):
		quit(1)
		return
	file.close()
	quit()
