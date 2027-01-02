extends Control

signal game_requested

const Registry := preload("res://motion_lab/model_registry.gd")
const Stage := preload("res://motion_lab/stage.gd")
const SafeFrame := preload("res://safe_frame.gd")
const CATEGORIES := ["All motions","Walk","Run / Dash","Jump / Land","Dodge / Parkour","Combat","Magic","Daily / Emote"]
const REFERENCES := {"Walk":"Walk","Run / Dash":"Run","Jump / Land":"Launch","Daily / Emote":"Resting"}
const RATE := [.25,.5,1.,1.5]
const CATALOG := "res://motion_lab/catalog.json"
const WRIST_STUDIES := [&"Female1Flight", &"Female1Touchdown", &"Female1RunningJump",
	&"UAL2_NinjaJump_Start", &"UAL2_NinjaJump_Land"]

var stage := Stage.new()
var safe := SafeFrame.new()
var body := BoxContainer.new()
var options := VBoxContainer.new()
var model_button := Button.new()
var profile_caption := Label.new()
var model_index := 0
var models: Array
var initial_registration := {}
var category := OptionButton.new()
var picker := OptionButton.new()
var speeds := OptionButton.new()
var camera_angles := Button.new()
var game := Button.new()
var next := Button.new()
var browse := Button.new()
var browser := ColorRect.new()
var search := LineEdit.new()
var origin_picker := OptionButton.new()
var matches := ItemList.new()
var browse_open := Button.new()
var browse_close := Button.new()
var play := Button.new()
var loop := Button.new()
var lod := Button.new()
var compare := Button.new()
var source_text := Button.new()
var note := Label.new()
var progress := ProgressBar.new()
var library: AnimationLibrary
var catalog: Dictionary
var visible_clips: Array[Dictionary] = []
var selected: Dictionary
var reference := {}
var last_draw_frame := -1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catalog = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	library = load("res://motion_lab/ExternalMotions.res")
	var config := Registry.read()
	if config.is_empty():
		get_tree().quit(1)
		return
	models = config.models
	stage.initial_registration = initial_registration
	create_layout()
	if not stage.actor:
		return
	for i in models.size():
		if models[i].id==stage.actor.registration.id:
			model_index = i
	update_model_labels()
	apply_category(0)
	if OS.has_feature("avd"):
		RenderingServer.frame_post_draw.connect(probe)
		lod.button_down.connect(func(): print("Lab input LOD down"))
		lod.pressed.connect(func(): print("Lab input LOD pressed near=",stage.near_view))

func _input(event: InputEvent) -> void:
	if OS.has_feature("avd") and event is InputEventScreenTouch:
		print("Lab input touch ",event.index," down=",event.pressed," at=",event.position,
			" lod=",lod.get_global_rect()," focus=",get_window().has_focus())

func create_layout() -> void:
	var background := ColorRect.new()
	background.color = Color("172c34")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(safe)
	var margin := MarginContainer.new()
	safe.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,18)
	var screen := VBoxContainer.new()
	screen.add_theme_constant_override("separation",12)
	margin.add_child(screen)
	var header := HBoxContainer.new()
	screen.add_child(header)
	var title := Label.new()
	title.text = "Motion Lab"
	title.add_theme_font_size_override("font_size",32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	prepare_button(header,game,"Game test",138)
	game.pressed.connect(func(): game_requested.emit())

	body.add_theme_constant_override("separation",12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_child(body)
	var bezel := PanelContainer.new()
	bezel.add_theme_stylebox_override("panel",panel_style(Color("3f595b"),10,2))
	bezel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bezel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(bezel)
	bezel.add_child(stage)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",panel_style(Color("203940"),10,12))
	body.add_child(panel)
	options.add_theme_constant_override("separation",6)
	panel.add_child(options)

	var model_row := make_row()
	prepare_button(model_row,model_button,"",105)
	model_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_button.pressed.connect(next_model)
	prepare_button(model_row,category,"",120)
	category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for name: String in CATEGORIES:
		category.add_item(name)
	category.item_selected.connect(apply_category)
	var selection := make_row()
	prepare_button(selection,picker,"",0)
	picker.fit_to_longest_item = false
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.item_selected.connect(select_index)
	prepare_button(selection,next,"Next",62)
	next.pressed.connect(next_clip)
	prepare_button(selection,browse,"Find",62)
	browse.pressed.connect(show_browser)

	prepare_button(options,source_text,"",0)
	source_text.modulate = Color("f6e7bc")
	source_text.pressed.connect(show_source)
	note.custom_minimum_size.y = 35
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size",15)
	note.modulate = Color("cad9d7")
	options.add_child(note)

	var playback := make_row()
	prepare_button(playback,play,"Pause",84)
	prepare_button(playback,loop,"Once",78)
	prepare_button(playback,speeds,"",92)
	play.pressed.connect(toggle_play)
	loop.pressed.connect(toggle_loop)
	for label in ["0.25×","0.5×","1×","1.5×"]:
		speeds.add_item(label)
	speeds.select(2)
	speeds.item_selected.connect(func(index: int): stage.rate = RATE[index])

	var view := make_row()
	prepare_button(view,camera_angles,"3/4 view",122)
	camera_angles.pressed.connect(func():
		stage.angle = (stage.angle+1)%Stage.ANGLES.size()
		camera_angles.text = ["3/4 view","Front view","Side view","Back view"][stage.angle]
		stage.update_view())
	prepare_button(view,lod,"Near detail",116)
	lod.pressed.connect(func():
		stage.near_view = not stage.near_view
		lod.text = "Near detail" if stage.near_view else "Far detail"
		stage.update_view())
	prepare_button(options,compare,"Compare with authored pose",0)
	compare.pressed.connect(compare_pose)

	progress.show_percentage = false
	progress.max_value = 1.
	progress.custom_minimum_size.y = 5
	progress.add_theme_stylebox_override("background",panel_style(Color("11242a"),4,0))
	progress.add_theme_stylebox_override("fill",panel_style(Color("bcdfc5"),4,0))
	options.add_child(progress)
	var caption := Label.new()
	caption.text = "In-place preview · gameplay foot IK off"
	caption.add_theme_font_size_override("font_size",14)
	caption.modulate = Color("c4d5d1")
	options.add_child(caption)
	profile_caption.add_theme_font_size_override("font_size",14)
	profile_caption.modulate = Color("f6e7bc")
	options.add_child(profile_caption)
	build_browser()

	safe.reframed.connect(layout)
	layout()

func panel_style(color: Color,radius: int,padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		style.set_content_margin(side,padding)
	return style

func make_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",7)
	options.add_child(row)
	return row

func prepare_button(parent: Container, button: Button, label: String, width: int) -> void:
	button.text = label
	button.custom_minimum_size = Vector2(width,44)
	button.add_theme_font_size_override("font_size",17)
	button.add_theme_stylebox_override("normal",panel_style(Color("305653"),8,9))
	button.add_theme_stylebox_override("hover",panel_style(Color("426861"),8,9))
	button.add_theme_stylebox_override("pressed",panel_style(Color("527961"),8,9))
	parent.add_child(button)

func layout() -> void:
	body.vertical = safe.size.x < 800. or safe.size.y > safe.size.x
	options.custom_minimum_size.x = 0. if body.vertical else 335.
	stage.custom_minimum_size = Vector2(260,250 if body.vertical else 220)
	picker.get_popup().max_size = Vector2i(0,mini(get_window().size.y-70,390))

func source_group(entry: Dictionary) -> String:
	var origin: Dictionary = catalog.sources[entry.source]
	return origin.get("collection", {
		"ACCAD":"ACCAD Female 1", "KayKit":"KayKit Adventures", "Quaternius":"Quaternius / KinemIQ"
	}.get(origin.kind,origin.kind))

func build_browser() -> void:
	safe.add_child(browser)
	browser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	browser.color = Color("172c34")
	var margin := MarginContainer.new()
	browser.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,18)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation",10)
	margin.add_child(panel)
	var header := HBoxContainer.new()
	panel.add_child(header)
	search.placeholder_text = "Search motions"
	search.custom_minimum_size.y = 44
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(search)
	prepare_button(header,browse_close,"Close",72)
	browse_close.pressed.connect(close_browser)
	prepare_button(panel,origin_picker,"",0)
	origin_picker.add_item("All sources")
	var groups := PackedStringArray()
	for entry: Dictionary in catalog.clips:
		var name := source_group(entry)
		if not name in groups:
			groups.append(name)
	groups.sort()
	for name in groups:
		origin_picker.add_item(name)
	origin_picker.get_popup().max_size = Vector2i(0,300)
	matches.size_flags_vertical = Control.SIZE_EXPAND_FILL
	matches.add_theme_constant_override("v_separation",12)
	matches.add_theme_font_size_override("font_size",17)
	matches.add_theme_stylebox_override("selected",panel_style(Color("305653"),6,0))
	matches.add_theme_stylebox_override("selected_focus",panel_style(Color("426861"),6,0))
	panel.add_child(matches)
	prepare_button(panel,browse_open,"Play selected motion",0)
	browse_open.pressed.connect(open_match)
	matches.item_activated.connect(func(_index: int): open_match())
	matches.item_selected.connect(func(_index: int): browse_open.disabled = false)
	search.text_changed.connect(func(_query: String): refresh_matches())
	search.text_submitted.connect(func(_query: String): open_match())
	origin_picker.item_selected.connect(func(_index: int): refresh_matches())
	browser.hide()

func show_browser() -> void:
	browser.show()
	refresh_matches()

func close_browser() -> void:
	search.release_focus()
	browser.hide()

func refresh_matches() -> void:
	matches.clear()
	var query := search.text.strip_edges().to_lower()
	var filter := origin_picker.get_item_text(origin_picker.selected)
	for index in visible_clips.size():
		var entry := visible_clips[index]
		var origin := source_group(entry)
		var text: String = "%s · %s" % [entry.label,origin]
		var keywords: String = text+" "+entry.category+" "+entry.get("source_action",entry.id).replace("_"," ")
		if (origin_picker.selected==0 or origin==filter) and (query.is_empty() or query in keywords.to_lower()):
			var item := matches.add_item(text)
			matches.set_item_metadata(item,index)
	browse_open.disabled = matches.item_count==0
	matches.get_v_scroll_bar().value = 0.
	if matches.item_count>0:
		matches.select(0)

func open_match() -> void:
	var chosen := matches.get_selected_items()
	if not chosen.is_empty():
		select_index(matches.get_item_metadata(chosen[0]))
		close_browser()

func _unhandled_key_input(event: InputEvent) -> void:
	if browser.visible and event.is_action_pressed("ui_cancel"):
		close_browser()
		get_viewport().set_input_as_handled()

func update_model_labels() -> void:
	model_button.text = stage.actor.registration.label
	model_button.visible = models.size()>1
	profile_caption.text = "Cloth: "+stage.actor.cloth_profile.label
	if stage.actor.native_bag:
		profile_caption.text = "Cloth: Woven · Bag sleeve D"
	elif stage.actor.coat.free_sleeve:
		if not stage.actor.cloth_profile.woven_sleeve:
			profile_caption.text += " · Free sleeve"
	elif stage.actor.coat.hanging_sleeve:
		profile_caption.text += " · Hanging"
	elif stage.actor.coat.underarm_drape:
		profile_caption.text += " · Drape"
	if game.text!="Back to game":
		game.text = "Game test · Inertial" if stage.actor.cloth_profile.inertial_sleeve else "Game test"
		if stage.actor.coat.underarm_drape:
			game.text = "Game test · Drape"
		if stage.actor.coat.hanging_sleeve:
			game.text = "Game test · Hanging"
		if stage.actor.coat.free_sleeve:
			game.text = "Game test · Free sleeve"
		if stage.actor.cloth_profile.woven_sleeve or not stage.actor.registration.capabilities.game_test:
			game.text = "Game test · Woven"
		if stage.actor.coat.shaped_sleeve:
			game.text = "Game test · Rounded"
		if stage.actor.native_bag:
			game.text = "Game test · Bag D"

func next_model() -> void:
	var next_index := (model_index+1)%models.size()
	var phase := stage.clock/stage.clip.length
	var running := stage.playing
	var repeat := stage.looping
	stage.load_model(models[next_index])
	if stage.actor.registration.id!=models[next_index].id:
		return
	model_index = next_index
	apply(selected if reference.is_empty() else reference,phase)
	stage.playing = running
	stage.looping = repeat
	loop.text = "Loop" if repeat else "Once"
	update_model_labels()

func apply_category(index: int) -> void:
	visible_clips.clear()
	picker.clear()
	for entry: Dictionary in catalog.clips:
		if index!=0 and entry.category!=CATEGORIES[index]:
			continue
		visible_clips.append(entry)
		picker.add_item(entry.label)
	select_index(0)

func next_clip() -> void:
	select_index((picker.selected+1)%visible_clips.size())

func select_index(index: int) -> void:
	picker.select(index)
	selected = visible_clips[index]
	reference = {}
	apply(selected,0.)

func get_clip(entry: Dictionary) -> Animation:
	var id: String = entry.id
	if entry.source=="Actions.glb":
		return stage.actor.motion.actions.clips[id]
	if entry.get("game_resource",false):
		return load("res://avatar/humanoid/"+id+".res")
	return library.get_animation(id)

func apply(entry: Dictionary, fraction: float) -> void:
	var action := get_clip(entry)
	var origin: Dictionary = catalog.sources[entry.source]
	var passive := bool(entry.get("passive_wrists",false)) and not bool(origin.get("finger_tracks",false))
	stage.select(action,action.length*fraction,entry.loop,float(entry.get("stage_lift",0.)),
		StringName(entry.id) in WRIST_STUDIES,passive)
	source_text.text = origin.kind+"  ·  "+origin.license
	note.text = entry.note
	var can_compare: bool = entry.source!="Actions.glb" and REFERENCES.has(entry.category)
	compare.disabled = not can_compare and reference.is_empty()
	compare.text = "Return to "+selected.label if not reference.is_empty() else "Compare with authored pose"
	loop.text = "Loop" if stage.looping else "Once"

func show_source() -> void:
	var entry: Dictionary = selected if reference.is_empty() else reference
	var origin: Dictionary = catalog.sources[entry.source]
	var details := AcceptDialog.new()
	details.title = "Motion source"
	details.name = "SourceAcceptDialog"
	var lines := PackedStringArray([entry.label,source_group(entry),origin.author,origin.license,origin.get("member",entry.source)])
	if entry.has("action"):
		lines.append(entry.get("source_action",entry.action))
	if origin.has("source_root"):
		lines.append(origin.source_root+" · horizontal travel locked on stage")
	if entry.get("study",false) and absf(entry.stage_lift)>.001:
		lines.append("Fixed stage height adjustment   %+.0f mm" % (entry.stage_lift*1000.))
	if origin.has("url"):
		lines.append(origin.url)
		lines.append(origin.license_url)
	lines.append("")
	lines.append(entry.note)
	details.dialog_text = "
".join(lines)
	details.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.confirmed.connect(details.queue_free)
	details.canceled.connect(details.queue_free)
	add_child(details)
	details.popup_centered(Vector2i(370,270))

func compare_pose() -> void:
	var phase := stage.clock/stage.clip.length
	if reference.is_empty():
		var id: String = selected.get("reference",REFERENCES[selected.category])
		for entry: Dictionary in catalog.clips:
			if entry.id==id:
				reference = entry
				break
		apply(reference,phase)
	else:
		reference = {}
		apply(selected,phase)

func toggle_play() -> void:
	if not stage.playing and stage.clock>=stage.clip.length:
		stage.clock = 0.
		stage.draw_pose(1./60.)
	stage.playing = not stage.playing

func toggle_loop() -> void:
	stage.looping = not stage.looping
	loop.text = "Loop" if stage.looping else "Once"

func _process(_dt: float) -> void:
	if not stage.clip:
		return
	progress.value = stage.clock/stage.clip.length
	play.text = "Pause" if stage.playing else ("Replay" if stage.clock>=stage.clip.length else "Play")

func probe() -> void:
	if not stage.clip:
		return
	var frame := Engine.get_frames_drawn()
	if frame==last_draw_frame:
		return
	last_draw_frame=frame
	var current: String = selected.id if reference.is_empty() else reference.id
	print("Motion Lab frame ",JSON.stringify({"frame":frame,"size":[get_window().size.x,get_window().size.y],
		"clip":current,"time":stage.clock,"playing":stage.playing,"loop":stage.looping,"angle":stage.angle,
		"near":stage.actor.close,"bones":stage.actor.rig.get_bone_count(),"game":point(game),
		"panel":stage.actor.panel_status(),"model":stage.actor.registration.id,"profile":stage.actor.cloth_profile.id,"model_button":point(model_button),
		"underarm_drape":stage.actor.coat.underarm_drape,
		"hanging_sleeve":stage.actor.coat.hanging_sleeve,
		"free_sleeve":stage.actor.coat.free_sleeve,
		"next":point(next),"play":point(play),"loop_button":point(loop),"lod":point(lod),
		"browse":point(browse),"browser_open":browser.visible,"browse_play":point(browse_open),
		"browse_close":point(browse_close),"browse_source":point(origin_picker),"browse_count":matches.item_count,
		"compare":point(compare),"camera":point(camera_angles)}))

func point(button: Control) -> Array:
	var p := get_viewport().get_screen_transform()*button.get_global_rect().get_center()
	return [roundi(p.x),roundi(p.y)]
