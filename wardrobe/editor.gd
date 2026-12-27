extends Control

const Studio = preload("res://wardrobe/studio.gd")
const BOOK = preload("res://wardrobe/catalog.tres")
const SLOTS := ["Hair","Hair dye","Skin","Eyes","Jacket","Fabric","Bottom","Shoes","Pin"]
const INK := Color("183d42")
const CREAM := Color("fff6df")
const RED := Color("ad4338")
const GOLD := Color("e8b365")
signal finished
var studio: Studio
var selected := "Hair"
var draft := {}
var player: Studio.Traveler
var path := BOOK.FILE
var fingers: Dictionary[int,Vector2] = {}
var boxes: Dictionary[String,Rect2] = {}
var preview: Rect2
var failed := false
var scale_ui := 1.0
var origin := Vector2.ZERO

func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(layout)

func start(model: Studio.Traveler) -> void:
	if visible:
		return
	player = model
	draft = model.look.duplicate()
	selected = "Hair"
	failed = false
	studio = Studio.new()
	add_child(studio)
	studio.actor.wear(draft)
	studio.actor.rotation.y = -.2
	show()
	layout()
	trace("open")

func trace(action: String) -> void:
	if OS.has_feature("avd"):
		print("IslandLife closet ",action," ",draft.Hair)

func layout() -> void:
	fingers.clear()
	if not visible or not studio:
		return
	var vertical := size.y>=size.x*1.12
	scale_ui = minf(size.x/528,(size.y-340)/500) if vertical else minf(size.y/540,size.x/910)
	origin = Vector2((size.x-480*scale_ui)/2,size.y-502*scale_ui) if vertical else Vector2(size.x-508*scale_ui,(size.y-484*scale_ui)/2)
	preview = Rect2(0,0,size.x,origin.y-14) if vertical else Rect2(0,0,origin.x-30*scale_ui,size.y)
	var pixels := preview.size*(get_viewport().get_screen_transform()*get_global_transform_with_canvas()).get_scale()
	studio.size = Vector2i(pixels*minf(1.0,1100/maxf(pixels.x,pixels.y))).maxi(2)
	studio.refresh()
	arrange()

func box(key: String,x: float,y: float,w: float,h: float) -> void:
	boxes[key] = Rect2(origin+Vector2(x,y)*scale_ui,Vector2(w,h)*scale_ui)

func arrange() -> void:
	boxes.clear()
	for i in SLOTS.size():
		box(SLOTS[i],(i%3)*161,68+int(i/3)*51,152,44)
	var items := BOOK.options(selected)
	var colors := BOOK.palettes.has(selected)
	var width := 480.0/(4 if colors else items.size())
	for i in items.size():
		box(str(i),i%4*width,271+int(i/4)*63,width-9,55 if colors else 118)
	box("Cancel",0,417,143,54)
	box("Reset",154,417,132,54)
	box("Apply",297,417,174,54)
	queue_redraw()

func choose(key: String) -> void:
	if key=="Cancel" or key=="Apply":
		if key=="Apply":
			if not BOOK.commit(draft,path):
				failed = true
				queue_redraw()
				return
			player.wear(draft)
		draft = player.look.duplicate()
		trace(key)
		fingers.clear()
		hide()
		studio.queue_free()
		studio = null
		finished.emit()
		return
	if key=="Reset":
		draft = BOOK.defaults()
	elif key in SLOTS:
		selected = key
		studio.zoom = 3.35 if key in ["Eyes","Skin"] else 1.0
		if key in ["Eyes","Skin"]:
			studio.actor.rotation.y = 0
	else:
		draft[selected] = BOOK.options(selected)[int(key)]
		trace("preview")
	studio.actor.wear(draft)
	studio.refresh()
	arrange()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		fingers.clear()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		event = make_input_local(event)
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if not event.pressed or event.canceled:
			fingers.erase(event.index)
		elif preview.has_point(event.position) and fingers.size()<2:
			fingers[event.index] = event.position
		else:
			for key in boxes:
				if boxes[key].has_point(event.position):
					choose(key)
					return
	elif event is InputEventScreenDrag and fingers.has(event.index):
		get_viewport().set_input_as_handled()
		var old := fingers[event.index]
		if fingers.size()==1:
			studio.actor.rotation.y += (event.position.x-old.x)*TAU/preview.size.x
		else:
			var other: Vector2 = fingers.values()[1 if fingers.keys()[0]==event.index else 0]
			studio.zoom = clampf(studio.zoom*event.position.distance_to(other)/maxf(old.distance_to(other),1),1,4.7)
		fingers[event.index] = event.position
		studio.refresh()
		queue_redraw()

func card(rect: Rect2,bg: Color,active: bool = false) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(roundi(12*scale_ui))
	if active:
		style.set_border_width_all(ceili(3*scale_ui))
		style.border_color = GOLD
	draw_style_box(style,rect)

func label(r: Rect2,title: String,ink: Color,pt: float = 18) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(r.position.x,r.get_center().y+pt*scale_ui*.34),
		title,HORIZONTAL_ALIGNMENT_CENTER,r.size.x,roundi(pt*scale_ui),ink)

func _draw() -> void:
	if not visible or not studio:
		return
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	draw_rect(preview,Color("aec9be"))
	var center := preview.get_center()
	var radius := minf(preview.size.y,preview.size.x)*.44
	for i in 12:
		draw_circle(center,radius*(1-.04*i),Color("fff1ce18"),true,-1,true)
	draw_arc(center,radius*1.04,0,TAU,100,CREAM,1.5,true)
	draw_arc(center,radius*1.08,0,TAU,100,CREAM,1,true)
	if studio.zoom<1.03:
		draw_set_transform(Vector2(center.x,preview.size.y*.919),0,Vector2(1,.115))
		draw_circle(Vector2.ZERO,radius*.46,Color("17494a50"))
		draw_set_transform(Vector2.ZERO)
	draw_texture_rect(studio.get_texture(),preview,false)
	if studio.zoom<1.03:
		label(Rect2(0,preview.size.y-34*scale_ui,preview.size.x,32*scale_ui),"Drag to turn    /    Pinch to zoom",INK,15)
	draw_set_transform(origin,0,Vector2.ONE*scale_ui)
	draw_line(Vector2(0,54),Vector2(471,54),GOLD,1.5)
	draw_set_transform(Vector2.ZERO)
	label(Rect2(origin,Vector2(471,43)*scale_ui),"WARDROBE",CREAM,26)
	for key in SLOTS:
		card(boxes[key],CREAM if selected==key else Color("28555a"))
		label(boxes[key],key,INK if selected==key else CREAM)
	label(Rect2(origin+Vector2(0,221)*scale_ui,Vector2(471,41)*scale_ui),
		"Save failed. Try again." if failed else selected.to_upper()+"   /   "+str(BOOK.options(selected).find(draft[selected])+1)+" of "+str(BOOK.options(selected).size()),GOLD,16)
	var items := BOOK.options(selected)
	for i in items.size():
		var rect := boxes[str(i)]
		var active: bool = draft[selected]==items[i]
		if BOOK.palettes.has(selected):
			card(rect,Color(items[i]),active)
			if active:
				draw_circle(rect.get_center(),9*scale_ui,INK)
				draw_circle(rect.get_center(),5*scale_ui,CREAM)
		else:
			card(rect,CREAM if active else Color("c9dcd2"),active)
			icon(rect.get_center()-Vector2(0,13)*scale_ui,items[i])
			label(Rect2(rect.position+Vector2(0,84)*scale_ui,Vector2(rect.size.x,25*scale_ui)),items[i],INK,16)
	for key in ["Cancel","Reset","Apply"]:
		card(boxes[key],RED if key=="Apply" else Color("28555a"))
		label(boxes[key],key,CREAM,20)

func icon(p: Vector2,item: String) -> void:
	draw_set_transform(p,0,Vector2.ONE*scale_ui)
	match selected:
		"Hair":
			if item=="Twin buns":
				for side in [-1,1]:
					draw_circle(Vector2(side*19,-19),11,INK)
			if item=="Ponytail":
				draw_polyline([Vector2(7,-21),Vector2(22,-19),Vector2(33,20)],INK,13,true)
			draw_circle(Vector2(0,-6),22,INK)
			draw_rect(Rect2(-22,-7,44,39 if item=="Long" else 18 if item=="Bob" else 10),INK)
			draw_circle(Vector2(0,3),15,Color("dfad8b"))
			draw_colored_polygon([Vector2(-18,-13),Vector2(18,-14),Vector2(16,6),Vector2(-8,-6),Vector2(-18,7)],INK)
		"Jacket":
			var w := 35 if item=="Oracle" else 29
			var y := 23 if item=="Oracle" else -4 if item=="Ranger" else 10
			draw_colored_polygon([Vector2(-8,-28),Vector2(-25,-21),Vector2(-w,y),Vector2(-19,y),Vector2(-15,-4),Vector2(-18,26),Vector2(18,26),Vector2(15,-4),Vector2(19,y),Vector2(w,y),Vector2(25,-21),Vector2(8,-28)],INK)
			draw_line(Vector2(-8,-28),Vector2(7,9),GOLD,4)
			draw_rect(Rect2(-16,4,32,7),RED)
			if item=="Guard":
				for side in [-1,1]:
					draw_rect(Rect2(side*23-10,-22,20,14),RED)
		"Bottom":
			for side in [-1,1]:
				draw_line(Vector2(7*side,-20),Vector2(13*side,28),INK,12)
				if item!="Leggings":
					draw_line(Vector2(8*side,-23),Vector2(12*side,11),INK,24 if item=="Hakama" else 18)
			draw_rect(Rect2(-19,-26,38,7),RED)
		"Shoes":
			var y := -5 if item=="Tabi" else -31 if item=="Greaves" else -22
			draw_rect(Rect2(-17,y,23,47 if item=="Greaves" else 15-y),INK)
			draw_rect(Rect2(-20,y,29,7),RED)
			draw_line(Vector2(-17,16),Vector2(22,16),INK,15)
		"Pin":
			if item=="None":
				draw_circle(Vector2.ZERO,20,INK,false,3,true)
				draw_line(Vector2(-15,15),Vector2(15,-15),INK,3)
			elif item=="Camellia":
				for i in 5:
					draw_circle(Vector2.UP.rotated(TAU*i/5)*15,11,RED)
				draw_circle(Vector2.ZERO,8,GOLD)
			else:
				for i in range(-3,4):
					draw_line(Vector2(0,20),Vector2.UP.rotated(.34*i)*31,INK,6)
				draw_circle(Vector2(0,17),10,RED)
	draw_set_transform(Vector2.ZERO)
