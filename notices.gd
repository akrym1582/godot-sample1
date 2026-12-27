extends RefCounted

const FILE := "res://GodotNotices.txt"

static func compose() -> String:
	var version := Engine.get_version_info()
	var lines := PackedStringArray([
		"Traveler head, neck, hands and upper garment adapted from MakeHuman MPFB2 base mesh and adult target (CC0 1.0).",
		"Data Collection AB, Joel Palmius, Jonas Hauquier and MakeHuman contributors.",
		"https://github.com/makehumancommunity/mpfb2/tree/30c159e4632ce72a6c0c6ec9650987cf432608cc",
		"https://creativecommons.org/publicdomain/zero/1.0/",
		"",
		"Godot Engine %s" % version.string,
		version.hash,
		"",
		Engine.get_license_text(),
		"COMPONENTS AND COPYRIGHTS"
	])
	for component: Dictionary in Engine.get_copyright_info():
		lines.append("\n" + component.name)
		for part: Dictionary in component.parts:
			lines.append("Files: " + ", ".join(part.files))
			for holder: String in part.copyright:
				lines.append("Copyright " + holder)
			lines.append("License: " + part.license)
	lines.append("\nLICENSE TEXTS")
	var licenses := Engine.get_license_info()
	for id: String in licenses:
		lines.append("\n" + id)
		lines.append(licenses[id])
	return "\n".join(lines)

static func install(ui: Control) -> void:
	var open := preload("res://art.gd").button(ui,"Licenses",Vector2(32,24),Vector2(144,52))
	var panel := ColorRect.new()
	panel.name = "Notices"
	panel.color = Color("103f45")
	ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var close := preload("res://art.gd").button(panel,"Close",Vector2(32,24),Vector2(144,52))
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	panel.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 36
	scroll.offset_right = -36
	scroll.offset_top = 92
	scroll.offset_bottom = -24
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var body := Label.new()
	body.name = "Text"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size",18)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(body)
	panel.hide()
	open.pressed.connect(func() -> void:
		if body.text.is_empty():
			body.text = FileAccess.get_file_as_string(FILE) if FileAccess.file_exists(FILE) else compose()
		panel.show())
	close.pressed.connect(panel.hide)
