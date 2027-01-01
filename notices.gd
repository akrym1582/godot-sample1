extends RefCounted

const FILE := "res://GodotNotices.txt"

const ACCAD_MOTION := """MOTION ATTRIBUTION
Female1_B03_Walk1 and Female1_C20_RunToJumpToWalk — Open Motion Project, Female 1
ACCAD / The Ohio State University
https://accad.osu.edu/research/motion-lab/mocap-system-and-data
Creative Commons Attribution 3.0 Unported (CC BY 3.0)
https://creativecommons.org/licenses/by/3.0/
IslandLife adaptation: cropped, retargeted, resampled, root travel removed, wrist and walking loop adjusted, contact IK at gameplay speed. C20 flight and early touchdown blended into authored poses. The second launch is driven by gameplay."""

static func lab_credits() -> String:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://motion_lab/catalog.json"))
	var lines := PackedStringArray(["MOTION LAB ATTRIBUTION",
		"Preview adaptation: body retarget and 60 Hz resample. Horizontal root travel is locked.",
		"Some motions are cropped, loop-smoothed or wrist-corrected. See the local motion catalog for input identifiers and SHA-256."])
	for file: String in config.sources:
		var item: Dictionary = config.sources[file]
		if item.kind=="IslandLife":
			continue
		lines.append("\n"+item.get("member",file)+" • "+item.author+" • "+item.license)
		if item.get("archive","") in config.get("archives",{}):
			var archive: Dictionary = config.archives[item.archive]
			lines.append(archive.edition+" • upload "+archive.upload)
		lines.append(item.url)
		lines.append(item.license_url)
		for clip: Dictionary in config.clips:
			if clip.source==file and clip.has("action"):
				lines.append(clip.get("source_action",clip.action))
	return "
".join(lines)

static func compose() -> String:
	var version := Engine.get_version_info()
	var lines := PackedStringArray([
		"Traveler | IslandLife, akrym1582/godot-sample1, art/Traveler.blend (95cd496).",
		"Game meshes derived from the project source. No external texture files used.",
		"",
		ACCAD_MOTION,
		"",
		lab_credits(),
		"",
		"Godot Engine %s" % version.string,
		version.hash,
		"",
		Engine.get_license_text(),
		"COMPONENTS AND COPYRIGHTS"
	])
	if FileAccess.file_exists("res://panel/THIRD_PARTY.txt"):
		lines.append(FileAccess.get_file_as_string("res://panel/THIRD_PARTY.txt"))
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
