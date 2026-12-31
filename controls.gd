extends Control

signal motion_lab_requested
signal mode_requested
signal cleared
var automatic := false
var lab_available := false

signal orbit(delta: Vector2)
signal zoom(delta: float)
signal reset_requested
signal quality_requested
var eco := false
var stats := false
var average_ms := 0.
var samples := 0
var started := 0
const LAB := Rect2(310,88,148,52)
const STATS := Rect2(192,24,102,52)
const STATS_PANEL := Rect2(32,88,263,49)

func reset_stats() -> void:
	started = 0
	samples = 0
	average_ms = 0.
	queue_redraw()

func _process(_delta: float) -> void:
	if not stats or not visible:
		return
	# Wall time includes GPU stalls, unlike the capped physics delta.
	var now := Time.get_ticks_usec()
	if started == 0:
		started = now
		return
	samples += 1
	if now-started>=2000000:
		average_ms = (now-started)/1000./samples
		samples = 0
		started = now
		queue_redraw()


var stick := Vector2.ZERO
var jump_id := -1
var released_time := 0.
var completed_taps := 0
var jump: bool:
	get: return completed_taps > 0 or maxf(jump_time,released_time)>0.
var jump_time := 0.
var orbiting := false

var stick_id := -1
var dash_id := -1
var fingers: Dictionary[int,Vector2] = {}

# One tap may lead a landing by a few physics ticks. Never auto-repeat.
func take_jump(delta: float, grounded: bool) -> bool:
	# On slow displays two completed taps may arrive before one physics tick.
	# Consume separately, leaving a still-held contact cancellable.
	if automatic:
		if grounded and completed_taps > 0:
			completed_taps -= 1
			return true
		# Only one edge can be used in air. Discard extras before landing.
		var pressed := jump
		completed_taps = 0
		jump_time = 0.
		return pressed
	if grounded and jump:
		jump_time = 0.
		released_time = 0.
		return true
	jump_time = maxf(0.,jump_time-delta)
	released_time = maxf(0.,released_time-delta)
	return false

func mode_button() -> Rect2:
	# The narrow safe frame has no space between Stats and Detail.
	if size.x < 824:
		var button := Rect2(size.x-182,88,150,52)
		# Reserve the expanded meter even while hidden so the target stays put.
		if button.position.x < STATS_PANEL.end.x + 12:
			button.position.y = STATS_PANEL.end.y + 12
		return button
	return Rect2(size.x-514,24,150,52)

func center() -> Vector2:
	return Vector2(124,size.y-118)

func jump_center() -> Vector2:
	return size-Vector2(100,142)

func dash_center() -> Vector2:
	return size-Vector2(207,83)

func clear() -> void:
	reset_stats()
	stick_id = -1
	dash_id = -1
	stick = Vector2.ZERO
	jump_id = -1
	completed_taps = 0
	released_time = 0.
	jump_time = 0.
	orbiting = false
	fingers.clear()
	cleared.emit()
	queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_RESIZED]:
		if OS.has_feature("avd"):
			print("IslandLife clear ",what," ",fingers.size())
		clear()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# Only the stick and dash have continuously changing artwork.
	# Camera drag, pinch and jump taps do not change the HUD.
	var old_stick := stick
	var old_dash := dash_id
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		event = make_input_local(event)
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		var id: int = event.index
		if OS.has_feature("avd"):
			print("IslandLife touch ",p," ",event.pressed," ",size," id=",id,
				" device=",event.device," canceled=",event.canceled," long_press=",event.long_press,
				" owners=",stick_id,"/",dash_id,"/",jump_id,"/",fingers.keys())
		# Android reports a long press as another pressed event for the
		# existing touch. A reflow may already have cleared its old owner.
		if event.pressed and event.long_press:
			return
		if not event.pressed or event.canceled:
			if id == stick_id:
				stick_id = -1
				stick = Vector2.ZERO
			elif id == dash_id:
				dash_id = -1
			elif id == jump_id:
				jump_id = -1
				# Commit the unexpired part of a tap. A canceled later
				# contact cannot revoke an earlier completed tap.
				if automatic and not event.canceled and jump_time > 0.:
					completed_taps = mini(2,completed_taps+1)
				elif not automatic and not event.canceled:
					released_time = maxf(released_time,jump_time)
				jump_time = 0.
			elif fingers.has(id):
				fingers.erase(id)
				orbiting = false
			else:
				return
		elif p.distance_to(center()) <= 96 and stick_id < 0:
			stick_id = id
			move_stick(p)
		elif p.distance_to(jump_center()) <= 58:
			# Only the first finger owns Jump until release. Consume
			# additional presses here so they cannot rotate the camera.
			if jump_id<0:
				jump_id = id
				jump_time = .12
		elif not automatic and p.distance_to(dash_center()) <= 52 and dash_id < 0:
			dash_id = id
		elif lab_available and LAB.has_point(p):
			motion_lab_requested.emit()
		elif mode_button().has_point(p):
			mode_requested.emit()
		elif STATS.has_point(p):
			stats = not stats
			reset_stats()
		elif Rect2(size.x-348,24,150,52).has_point(p):
			clear()
			quality_requested.emit()
		elif Rect2(size.x-182,24,150,52).has_point(p):
			reset_requested.emit()
		elif p.x > size.x*0.45 and fingers.size() < 2:
			fingers[id] = p
		else:
			return
	elif event is InputEventScreenDrag:
		var id: int = event.index
		var p: Vector2 = event.position
		if id == stick_id:
			move_stick(p)
		elif fingers.has(id):
			if fingers.size() == 1:
				# Ignore tap jitter, but accumulate slow initial movement.
				var offset := p-fingers[id]
				if not orbiting:
					if OS.has_feature("avd") and offset.length()>4.:
						print("IslandLife drag ",p," ",offset)
					if offset.length()<=4.:
						get_viewport().set_input_as_handled()
						return
					offset -= offset.normalized()*4.
					orbiting = true
				orbit.emit(offset)
			else:
				var other: Vector2 = fingers.values()[1 if fingers.keys()[0] == id else 0]
				zoom.emit(other.distance_to(fingers[id])-other.distance_to(p))
			fingers[id] = p
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()
	if old_stick != stick or old_dash != dash_id:
		queue_redraw()

func move_stick(p: Vector2) -> void:
	var offset := p-center()
	stick = offset.normalized()*clampf((offset.length()-8.)/56.,0.,1.)

func disc(p: Vector2, r: float, color: Color, caption: String = "") -> void:
	draw_circle(p+Vector2(0,4),r,Color("173f5044"),true,-1,true)
	draw_circle(p,r,color,true,-1,true)
	draw_circle(p,r,Color("fff8da"),false,3,true)
	if caption:
		draw_string(ThemeDB.fallback_font,p+Vector2(-r,7),caption,HORIZONTAL_ALIGNMENT_CENTER,2*r,21)

func _draw() -> void:
	disc(center(),78,Color("11334178"))
	var ticks := PackedVector2Array()
	for i in 4:
		var axis := Vector2.UP.rotated(i*PI*.5)
		var edge := center()+axis*57.
		var wing := axis.orthogonal()*8.
		var tip := edge+axis*7.
		ticks.append_array(PackedVector2Array([edge-wing,tip,tip,edge+wing]))
	draw_multiline(ticks,Color("fff8dad9"),3.,true)
	disc(center()+stick*52,32,Color("fff4c9"))
	disc(jump_center(),53,Color("a9472bed"),"Jump")
	if not automatic:
		disc(dash_center(),45,Color("bd7826") if dash_id >= 0 else Color("145159db"),"Dash")
	var style := StyleBoxFlat.new()
	style.bg_color = Color("145159df")
	style.set_corner_radius_all(22)
	style.set_border_width_all(1)
	style.border_color = Color("fff8dac0")
	draw_style_box(style,Rect2(size.x-182,24,150,52))
	draw_string(ThemeDB.fallback_font,Vector2(size.x-182,57),"To plaza",HORIZONTAL_ALIGNMENT_CENTER,150,18)
	style.bg_color = Color("172f42d9")
	draw_style_box(style,Rect2(size.x-348,24,150,52))
	draw_string(ThemeDB.fallback_font,Vector2(size.x-348,57),("Detail: Low" if eco else "Detail: High"),HORIZONTAL_ALIGNMENT_CENTER,150,18)

	draw_style_box(style,STATS)
	draw_string(ThemeDB.fallback_font,Vector2(192,57),"Stats",HORIZONTAL_ALIGNMENT_CENTER,102,18)
	if stats:
		style.bg_color = Color("112635e0")
		draw_style_box(style,STATS_PANEL)
		var label := "%.1f fps   %.1f ms"%[1000./average_ms,average_ms] if average_ms>0 else "Sampling..."
		draw_string(ThemeDB.fallback_font,Vector2(32,120),label,HORIZONTAL_ALIGNMENT_CENTER,263,19)
	if lab_available:
		style.bg_color = Color("172f42d9")
		draw_style_box(style,LAB)
		draw_string(ThemeDB.fallback_font,LAB.position+Vector2(0,33),"Motion Lab",HORIZONTAL_ALIGNMENT_CENTER,LAB.size.x,18)
	var button := mode_button()
	style.bg_color = Color("17604cef") if automatic else Color("172f42d9")
	draw_style_box(style,button)
	draw_string(ThemeDB.fallback_font,button.position+Vector2(0,33),
		"Auto run: On" if automatic else "Auto run: Off",HORIZONTAL_ALIGNMENT_CENTER,button.size.x,18)
