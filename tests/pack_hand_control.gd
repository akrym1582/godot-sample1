extends SceneTree

const Developer := preload("res://tools/single_humanoid/single_traveler.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(1)
		return
	var body := Developer.read_body(args[0])
	if not body:
		quit(1)
		return
	var scene := PackedScene.new()
	var result := scene.pack(body)
	body.free()
	if result==OK:
		result=ResourceSaver.save(scene,args[1])
	quit(int(result!=OK))
