extends SceneTree

const Reader := preload("res://tools/single_humanoid/single_traveler.gd")
const FINGERS := ["Thumb","Index","Middle","Ring","Little"]
const BODY := ["Pelvis","Spine","Head","ArmL","ArmR","ElbowL","ElbowR","HandL","HandR",
	"ThighL","ThighR","KneeL","KneeR","FootL","FootR"]

func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size()!=2:
		quit(1)
		return
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://motion_lab/catalog.json"))
	var library := AnimationLibrary.new()
	library.resource_scene_unique_id = "AnimationLibrary_MotionLab"
	for item: Dictionary in config.clips:
		if item.source=="Actions.glb" or item.get("game_resource",false):
			continue
		var folder: String = item.id+"-wrist" if item.get("wrist",false) else item.id
		var input: String = arguments[0].path_join(folder).path_join(item.id+".glb")
		var clip := read_clip(input,item.id,config.sources[item.source].get("finger_tracks",false))
		if not clip or library.add_animation(item.id,clip)!=OK:
			push_error("Cannot pack "+item.id)
			quit(1)
			return
	print("PACKED motion-only clips ",library.get_animation_list())
	quit(int(ResourceSaver.save(library,arguments[1])!=OK))

static func is_finger(bone: String) -> bool:
	var path := bone.split(".")
	return path.size()==3 and path[0] in FINGERS and path[1] in ["01","02","03"] and path[2] in ["L","R"]

func read_clip(path: String, id: String, fingers: bool) -> Animation:
	var body := Reader.read_body(path)
	if not body:
		return null
	var player := body.get_node("AnimationPlayer") as AnimationPlayer
	var names := player.get_animation_list()
	var source := player.get_animation(names[0]) if names.size()==1 else null
	var clip := Animation.new()
	clip.resource_name = id
	clip.resource_scene_unique_id = "Animation_"+id
	if source:
		clip.length = source.length
		clip.step = source.step
		for i in source.get_track_count():
			var kind := source.track_get_type(i)
			var bone := source.track_get_path(i).get_subname(0)
			if (kind==Animation.TYPE_ROTATION_3D and (String(bone) in BODY or (fingers and is_finger(bone)))
					or kind==Animation.TYPE_POSITION_3D and bone==&"Pelvis"):
				source.copy_track(i,clip)
	body.free()
	return clip if clip.get_track_count()==(46 if fingers else 16) else null
