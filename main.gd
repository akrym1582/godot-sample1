extends Node3D
const Art = preload("res://art.gd")
var changed := false
func _ready() -> void:
	Art.light(self)
	Art.part(self,Vector3(0,-0.6,0),Vector3(100,0.2,100),"40c5cd","box")
	Art.part(self,Vector3(0,-0.38,0),Vector3(8,0.55,7),"ffe2a6","disc")
	Art.part(self,Vector3(0,-0.12,0),Vector3(7,0.24,6),"98d764","disc")
	for x in [-2,2]:
		Art.part(self,Vector3(x,0.65,-1),Vector3(0.32,1.3,0.32),"995737","disc")
		Art.part(self,Vector3(x,1.65,-1),Vector3(1.7,2,1.7),"32ad73")
		for i in range(5):
			Art.part(self,Vector3(x+i*0.25,0.09,1+sin(i)),Vector3.ONE*0.2,"fff3c2")
	for x in [-0.17,0.17]:
		Art.part(self,Vector3(x,0.23,0),Vector3(0.26,0.46,0.29),"30435c","disc")
		Art.part(self,Vector3(x*2,0.64,0),Vector3(0.21,0.46,0.22),"ffcb98")
	var shirt := Art.part(self,Vector3(0,0.67,0),Vector3(0.69,0.8,0.59),"ff6055")
	Art.part(self,Vector3(0,1.32,0),Vector3(0.97,0.95,0.93),"ffcb98")
	Art.part(self,Vector3(0,1.61,-0.06),Vector3(1.04,0.64,1),"633942")
	for x in [-0.18,0.18]:
		Art.part(self,Vector3(x,1.34,0.43),Vector3(0.09,0.15,0.07),"382d43")
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0,2.9,5)
	cam.look_at(Vector3(0,0.8,0))
	cam.fov = 44
	var ui := Control.new()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	var b := Art.button(ui,"Change color",Vector2(380,448),Vector2(200,60))
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	b.offset_left = -100
	b.offset_right = 100
	b.offset_top = -92
	b.offset_bottom = -32
	b.pressed.connect(func() -> void:
		changed = !changed
		shirt.material_override.albedo_color = Color("339aff" if changed else "ff6055"))
	preload("res://notices.gd").install(ui)
