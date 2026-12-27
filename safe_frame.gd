extends Control

# Android returns the safe rectangle in window pixels, including cutout insets.
# A common frame keeps CanvasItem drawing, GUI events and raw touches aligned.
signal reframed
var poll := 0.0

func _ready() -> void:
	get_viewport().size_changed.connect(refresh)
	set_process(OS.has_feature("android"))
	refresh()

func _process(delta: float) -> void:
	# Insets can arrive after the surface resize or change without a new size.
	poll -= delta
	if poll<=0:
		poll = .25
		refresh()

func refresh() -> void:
	var view := get_viewport()
	var rect := view.get_visible_rect()
	if OS.has_feature("android"):
		var area := Rect2(DisplayServer.get_display_safe_area())
		if area.has_area():
			var local := view.get_screen_transform().affine_inverse()*area
			var visible := rect.intersection(local)
			if visible.has_area():
				rect = visible
	place(rect)

func place(rect: Rect2) -> void:
	if not rect.has_area():
		return
	# Keep the HUD reachable on tall phones. Leave room for all three top buttons.
	var factor := minf(rect.size.x/660,rect.size.y/540)
	var new_size := rect.size/factor
	var new_scale := Vector2.ONE*factor
	if position.is_equal_approx(rect.position) and scale.is_equal_approx(new_scale) and size.is_equal_approx(new_size):
		return
	position = rect.position
	scale = new_scale
	size = new_size
	reframed.emit()
