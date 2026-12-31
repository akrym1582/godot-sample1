extends SceneTree
## Part 1 writes a disposable project with real Godot AnimationLibrary import settings.
## Part 2 runs there after --headless --import and compares the produced libraries.

const Bridge := preload("res://tools/humanoid_study/rig_bridge.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var ok := false
	if args.size()==4 and args[0]=="prepare":
		ok = prepare(args[1],args[2],args[3])
	elif args==PackedStringArray(["check"]):
		ok = compare_imports()
	if not ok:
		push_error("Importer study failed. Use prepare <motion.glb> <canonical.glb> <new directory>, then check in the generated project.")
	quit(0 if ok else 1)

func prepare(path: String, canonical: String, out: String) -> bool:
	if not out.is_absolute_path() or DirAccess.dir_exists_absolute(out) 			or ProjectSettings.localize_path(out).begins_with("res://"):
		return false
	if DirAccess.make_dir_recursive_absolute(out)!=OK:
		return false
	var file := FileAccess.open(out.path_join("project.godot"),FileAccess.WRITE)
	if not file:
		return false
	file.store_string("config_version=5\n[application]\nconfig/name=\"Traveler rig import study\"\n")
	file.close()
	for script in ["editor_import.gd","rig_bridge.gd"]:
		var sub := out.path_join("tools/humanoid_study")
		DirAccess.make_dir_recursive_absolute(sub)
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tools/humanoid_study/"+script),sub.path_join(script))
	var bridge := Bridge.new()
	var scene := Bridge.open_glb(path)
	if scene==null:
		return false
	var rig := scene.find_child("Skeleton3D",true,false) as Skeleton3D
	if not rig:
		scene.free()
		return false
	var import_id := String(rig.get_meta("import_id","PATH:"+String(scene.get_path_to(rig))))
	scene.free()
	if ResourceSaver.save(bridge.bone_map(false),out.path_join("LegacyMap.tres"))!=OK:
		return false
	# ConfigFile needs a path on the Resource so it writes a Resource("res://…")
	# reference. It resolves inside the disposable project on the import run.
	var map := bridge.bone_map(false)
	map.take_over_path("res://LegacyMap.tres")
	for basename: String in ["Original","Mapped","Canonical"]:
		var resource := basename+".glb"
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(canonical if basename=="Canonical" else path),out.path_join(resource))!=OK:
			return false
		var config := ConfigFile.new()
		config.set_value("remap","importer","animation_library")
		config.set_value("remap","importer_version",1)
		config.set_value("remap","type","AnimationLibrary")
		config.set_value("deps","source_file","res://"+resource)
		config.set_value("params","animation/fps",60)
		config.set_value("params","animation/remove_immutable_tracks",false)
		if basename=="Mapped":
			config.set_value("params","_subresources",{"nodes":{import_id:{
				"retarget/bone_map": map,
				"retarget/bone_renamer/rename_bones": true,
				"retarget/bone_renamer/unique_node/make_unique": false,
				"retarget/rest_fixer/retarget_method": 0,
				"retarget/rest_fixer/apply_node_transforms": false,
				"retarget/rest_fixer/normalize_position_tracks": false,
				"retarget/remove_tracks/unimportant_positions": false,
			}}})
		if config.save(out.path_join(resource+".import"))!=OK:
			return false
	print("Prepare import study ",out," ",import_id)
	return true

func compare_imports() -> bool:
	var original := load("res://Original.glb") as AnimationLibrary
	var mapped := load("res://Mapped.glb") as AnimationLibrary
	var canonical := load("res://Canonical.glb") as AnimationLibrary
	var map := load("res://LegacyMap.tres") as BoneMap
	if not original or not mapped or not canonical or not map:
		return false
	for name in original.get_animation_list():
		var a := original.get_animation(name)
		var b := mapped.get_animation(name)
		var c := canonical.get_animation(name)
		if not b or not c or a.get_track_count()!=c.get_track_count() \
				or not is_equal_approx(a.length,b.length) or not is_equal_approx(a.length,c.length):
			return false
		var checked := {}
		for i in a.get_track_count():
			var path := a.track_get_path(i)
			var semantic := map.find_profile_bone_name(path.get_subname(0))
			var expected := semantic if not semantic.is_empty() else path.get_subname(0)
			var target := NodePath(String(path.get_concatenated_names())+":"+String(expected))
			var kind := a.track_get_type(i)
			for other in [b,c]:
				var j: int = other.find_track(target,kind)
				if j<0 or a.track_get_key_count(i)!=other.track_get_key_count(j):
					return false
				for k in a.track_get_key_count(i):
					if a.track_get_key_value(i,k)!=other.track_get_key_value(j,k):
						return false
			checked[b.find_track(target,kind)] = true
		# The Godot renamer adds reference keys for unmoving mapped joints.
		# Detect and report them. They should not be added to a live grip layer.
		var defaults := 0
		for j in b.get_track_count():
			if not checked.has(j):
				if b.track_get_key_count(j)!=1 or b.track_get_type(j)!=Animation.TYPE_ROTATION_3D:
					return false
				defaults += 1
		print("PASS editor AnimationLibrary parity ",name," motion tracks=",checked.size(),
			" extra static BoneMap tracks=",defaults)
	return true
