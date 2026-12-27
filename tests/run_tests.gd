extends SceneTree

func _initialize() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("res://export_presets.cfg") != OK or not cfg.get_value("preset.0.options","architectures/arm64-v8a",false):
		quit(1)
	else:
		print("PASS Android preset")
		quit()
