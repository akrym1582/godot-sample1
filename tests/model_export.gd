extends SceneTree

# The game already consumes glTF. Copy the exact reviewed input for inspection.
func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(dir)
	quit(DirAccess.copy_absolute(ProjectSettings.globalize_path("res://avatar/Traveler.glb"),dir+"/Traveler.glb"))
